defmodule GestorAusencias.TimeOff do
  @moduledoc """
  The TimeOff context: requesting, reviewing and listing absences.

  Every public function takes the caller's `%Scope{}` first and only
  returns or changes data that user is allowed to see:

    * employees see and cancel their own requests;
    * managers review their direct reports' requests;
    * everyone sees their team's calendar.

  Changes are broadcast over Phoenix.PubSub so open pages update live.
  """

  import Ecto.Query, warn: false

  alias GestorAusencias.{Accounts, Repo}
  alias GestorAusencias.Accounts.{Scope, User}
  alias GestorAusencias.TimeOff.{AbsenceType, Balance, Request}

  @pubsub GestorAusencias.PubSub

  ## Live updates

  @doc """
  Subscribes the caller process (a LiveView) to changes of the user's own requests.
  Messages have the shape `{:time_off, event, %Request{}}`.
  """
  def subscribe_own_requests(%Scope{user: user}) do
    Phoenix.PubSub.subscribe(@pubsub, user_topic(user.id))
  end

  @doc "Subscribes to changes of any request in the user's team."
  def subscribe_team(%Scope{user: user}) do
    Phoenix.PubSub.subscribe(@pubsub, team_topic(Accounts.team_id(user)))
  end

  defp broadcast({:ok, %Request{} = request}, event) do
    request = Repo.preload(request, [:user, :reviewed_by], force: true)
    message = {:time_off, event, request}

    # The owner, their team, and the manager who reviews them (whose own
    # team topic differs when the requester is a manager).
    [user_topic(request.user_id), team_topic(Accounts.team_id(request.user))]
    |> Enum.concat(
      if request.user.manager_id, do: [team_topic(request.user.manager_id)], else: []
    )
    |> Enum.uniq()
    |> Enum.each(&Phoenix.PubSub.broadcast(@pubsub, &1, message))

    {:ok, request}
  end

  defp broadcast(error, _event), do: error

  defp user_topic(user_id), do: "time_off:user:#{user_id}"
  defp team_topic(team_id), do: "time_off:team:#{team_id}"

  ## Employee: own requests

  @doc "The user's requests, newest first."
  def list_own_requests(%Scope{user: user}) do
    from(r in Request,
      where: r.user_id == ^user.id,
      order_by: [desc: r.start_date, desc: r.id],
      preload: [:reviewed_by]
    )
    |> Repo.all()
  end

  @doc "One balance per absence type for `year`."
  def list_balances(%Scope{user: user}, year) do
    active = active_requests_of(user.id)
    Enum.map(AbsenceType.keys(), &Balance.compute(&1, year, active))
  end

  @doc """
  A changeset for the request form, with every validation applied
  (including overlap and balance), so the form can show errors while typing.
  Accepts the same options as `create_request/3`.
  """
  def change_request(%Scope{} = scope, attrs \\ %{}, opts \\ []) do
    build_request_changeset(scope, attrs, opts)
  end

  @doc """
  Creates a pending request for the logged-in user.

  ## Options

    * `:today` - override today's date (for tests).
  """
  def create_request(%Scope{} = scope, attrs, opts \\ []) do
    in_transaction(fn ->
      # Two requests sent at once would both read the same balance, so each
      # one waits for the user's row before checking it.
      Repo.one!(from u in User, where: u.id == ^scope.user.id, select: u.id, lock: "FOR UPDATE")

      scope
      |> build_request_changeset(attrs, opts)
      |> Repo.insert(mode: :savepoint)
    end)
    |> broadcast(:created)
  end

  defp build_request_changeset(%Scope{user: user}, attrs, opts) do
    opts = Keyword.put(opts, :active_requests, active_requests_of(user.id))

    %Request{user_id: user.id}
    |> Request.create_changeset(attrs, opts)
  end

  @doc "Cancels one of the user's own pending requests."
  def cancel_request(%Scope{user: user}, request_id) do
    in_transaction(fn ->
      from(r in Request, where: r.id == ^request_id and r.user_id == ^user.id, lock: "FOR UPDATE")
      |> Repo.one!()
      |> Request.cancel_changeset()
      |> Repo.update()
    end)
    |> broadcast(:cancelled)
  end

  # Runs `fun` in a transaction, so the row it locks stays locked until the
  # change is saved, and returns its result. An invalid changeset is a normal
  # result, not a reason to roll back: `Demo.reset!/1` calls this inside its
  # own transaction and goes on after a request it can't create.
  defp in_transaction(fun) do
    {:ok, result} = Repo.transact(fn -> {:ok, fun.()} end)
    result
  end

  defp active_requests_of(user_id) do
    from(r in Request,
      where: r.user_id == ^user_id and r.status in ^Request.active_statuses()
    )
    |> Repo.all()
  end

  ## Manager: reviews

  @doc "Pending requests of the manager's direct reports, soonest first."
  def list_pending_reviews(%Scope{user: manager}) do
    from(r in Request,
      join: u in assoc(r, :user),
      where: u.manager_id == ^manager.id and r.status == :pending,
      order_by: [asc: r.start_date, asc: r.id],
      preload: [user: u]
    )
    |> Repo.all()
  end

  @doc "The manager's latest decisions."
  def list_recent_reviews(%Scope{user: manager}, limit \\ 10) do
    from(r in Request,
      join: u in assoc(r, :user),
      where: u.manager_id == ^manager.id and r.status in [:approved, :rejected],
      order_by: [desc: r.reviewed_at, desc: r.id],
      limit: ^limit,
      preload: [user: u]
    )
    |> Repo.all()
  end

  @doc """
  For each request, the other team members' active requests on the same
  days, so a manager sees who else is off before approving.

  Returns a map of `request_id => [%Request{}]`.
  """
  def team_overlaps(%Scope{}, []), do: %{}

  def team_overlaps(%Scope{user: manager}, requests) do
    first = requests |> Enum.map(& &1.start_date) |> Enum.min(Date)
    last = requests |> Enum.map(& &1.end_date) |> Enum.max(Date)
    team = team_requests_between(manager, first, last)

    Map.new(requests, fn request ->
      others =
        Enum.filter(team, &(&1.user_id != request.user_id and Request.overlaps?(&1, request)))

      {request.id, others}
    end)
  end

  @doc """
  The requester's balance for the request's type and year, as the manager
  sees it while deciding. `request.user` must be one of the manager's
  direct reports (otherwise raises `FunctionClauseError`).
  """
  def balance_for_review(%Scope{user: %User{id: manager_id}}, %Request{
        user: %User{manager_id: manager_id} = requester,
        type: type,
        start_date: start_date
      }) do
    Balance.compute(type, start_date.year, active_requests_of(requester.id))
  end

  @doc """
  Approves (`:approved`) or rejects (`:rejected`) a pending request.

  Only the first decision counts: the request is locked while it is reviewed,
  so one that arrives at the same moment finds it no longer pending.

  Raises `Ecto.NoResultsError` if the request doesn't belong to one of
  the manager's direct reports, which Phoenix turns into a 404.
  """
  def review_request(%Scope{user: manager}, request_id, decision, attrs \\ %{})
      when decision in [:approved, :rejected] do
    in_transaction(fn ->
      from(r in Request,
        join: u in assoc(r, :user),
        where: r.id == ^request_id and u.manager_id == ^manager.id,
        lock: fragment("FOR UPDATE OF ?", r)
      )
      |> Repo.one!()
      |> Request.review_changeset(decision, attrs, manager)
      |> Repo.update()
    end)
    |> broadcast(decision)
  end

  @doc """
  Undoes the manager's decision on a request, which is pending again.

  It fails once the absence has started, or if the employee has used the days of a
  rejected request for something else (see `Request.reopen_changeset/2`).

  Raises `Ecto.NoResultsError` like `review_request/4`.

  ## Options

    * `:today` - override today's date (for tests).
  """
  def reopen_request(%Scope{user: manager}, request_id, opts \\ []) do
    in_transaction(fn ->
      # Undoing a rejection takes days from the balance, like asking for them, so it
      # waits for the same row as `create_request/3`: the employee's.
      user_id =
        Repo.one!(
          from u in User,
            join: r in Request,
            on: r.user_id == u.id,
            where: r.id == ^request_id and u.manager_id == ^manager.id,
            select: u.id,
            lock: fragment("FOR UPDATE OF ?", u)
        )

      from(r in Request, where: r.id == ^request_id, lock: "FOR UPDATE")
      |> Repo.one!()
      |> Request.reopen_changeset(
        Keyword.put(opts, :active_requests, active_requests_of(user_id))
      )
      |> Repo.update()
    end)
    |> broadcast(:reopened)
  end

  ## Team calendar

  @doc """
  Active requests of the user's team that touch the `first..last` period.

  ## Filters

    * `:user_id` - only this team member.
    * `:type` - only this absence type.
  """
  def list_team_absences(%Scope{user: user}, %Date{} = first, %Date{} = last, filters \\ %{}) do
    user
    |> team_requests_query(first, last)
    |> filter_by(:user_id, filters[:user_id])
    |> filter_by(:type, filters[:type])
    |> Repo.all()
  end

  defp team_requests_between(%User{} = user, first, last) do
    user |> team_requests_query(first, last) |> Repo.all()
  end

  defp team_requests_query(%User{} = user, first, last) do
    team_id = Accounts.team_id(user)

    from(r in Request,
      join: u in assoc(r, :user),
      where: u.id == ^team_id or u.manager_id == ^team_id,
      where: r.status in ^Request.active_statuses(),
      where: r.start_date <= ^last and r.end_date >= ^first,
      order_by: [asc: r.start_date],
      preload: [user: u]
    )
  end

  defp filter_by(query, _field, nil), do: query
  defp filter_by(query, :user_id, user_id), do: where(query, [r], r.user_id == ^user_id)
  defp filter_by(query, :type, type), do: where(query, [r], r.type == ^type)

  ## JSON API

  @doc """
  Requests the user may read through the API: their own and, for
  managers, their direct reports'.

  ## Filters

    * `:status` - one status atom.
    * `:year` - requests starting in that year.
  """
  def list_visible_requests(%Scope{user: user}, filters \\ %{}) do
    from(r in Request,
      join: u in assoc(r, :user),
      where: r.user_id == ^user.id or u.manager_id == ^user.id,
      order_by: [asc: r.start_date, asc: r.id],
      preload: [user: u]
    )
    |> filter_status(filters[:status])
    |> filter_year(filters[:year])
    |> Repo.all()
  end

  @doc "One request the user may read through the API, or `nil`."
  def get_visible_request(%Scope{user: user}, id) do
    from(r in Request,
      join: u in assoc(r, :user),
      where: r.id == ^id and (r.user_id == ^user.id or u.manager_id == ^user.id),
      preload: [user: u]
    )
    |> Repo.one()
  end

  defp filter_status(query, nil), do: query
  defp filter_status(query, status), do: where(query, [r], r.status == ^status)

  defp filter_year(query, nil), do: query

  defp filter_year(query, year) do
    {:ok, first} = Date.new(year, 1, 1)
    {:ok, last} = Date.new(year, 12, 31)
    where(query, [r], r.start_date >= ^first and r.start_date <= ^last)
  end
end
