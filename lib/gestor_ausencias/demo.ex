defmodule GestorAusencias.Demo do
  @moduledoc """
  The demo team: a manager, five employees and a few requests in every state.

  `priv/repo/seeds.exs` creates it in development. In the public demo,
  `GestorAusencias.Demo.DailyReset` creates it again every day, so visitors
  always start from the same data and the dates stay current.

  Two settings control the demo:

    * `:demo_accounts` - list the accounts on the login page, each with a
      one-click login button (`config/dev.exs`, and the public demo).
    * `:public_demo` - the app is online for anyone to try: the accounts'
      email and password can't be changed, there is no magic-link login and
      the data is reset daily. Set by `DEMO_MODE=true` (`config/runtime.exs`).

  The names are fictional and the emails use the reserved example.com domain.
  """

  import Ecto.Query, only: [from: 2]

  require Logger

  alias GestorAusencias.{Accounts, LocalDate, Repo, TimeOff}
  alias GestorAusencias.Accounts.{Scope, User, UserToken}
  alias GestorAusencias.TimeOff.{Request, WorkingDays}
  alias GestorAusenciasWeb.UserAuth

  @password "vacaciones2027"

  # Any fixed number: it identifies the lock taken while the data is reset.
  @reset_lock 20_270_104

  # A small shared CPU can need longer than the usual 15 seconds.
  @reset_timeout :timer.minutes(3)

  @manager %{name: "Laura Gómez", email: "laura@example.com", role: :manager}

  @employees [
    %{name: "Ana Ruiz", email: "ana@example.com"},
    %{name: "Carlos Martín", email: "carlos@example.com"},
    %{name: "Lucía Fernández", email: "lucia@example.com"},
    %{name: "Javier Sánchez", email: "javier@example.com"},
    %{name: "Marta López", email: "marta@example.com"}
  ]

  def password, do: @password
  def manager, do: @manager
  def employees, do: Enum.map(@employees, &Map.put(&1, :role, :employee))
  def accounts, do: [manager() | employees()]

  @doc "True when the login page should list the demo accounts."
  def enabled?, do: Application.get_env(:gestor_ausencias, :demo_accounts, false)

  @doc "True when the app runs as a public demo (see the module docs)."
  def public?, do: Application.get_env(:gestor_ausencias, :public_demo, false)

  @doc """
  Creates the demo team unless it already exists. Dates are relative to `today`.

  Returns `:created` or `:exists`.
  """
  def seed(today \\ LocalDate.today()) do
    if Repo.get_by(User, email: @manager.email) do
      :exists
    else
      create_team!(today)
      :created
    end
  end

  @doc """
  Deletes every user and request, then creates the demo team again.

  Pages left open by the deleted accounts are disconnected, so they go back to
  the login page instead of failing on the next click.

  Only for the demo database: it removes all data.
  """
  def reset!(today \\ LocalDate.today()) do
    reset_when(today, fn -> :reset end)
    :ok
  end

  @doc """
  Resets the demo if it was created before `today`, or creates it if missing.

  Returns `:fresh` (nothing to do), `:reset` or `:created`.
  """
  def reset_if_stale!(today \\ LocalDate.today()) do
    reset_when(today, fn ->
      case Repo.get_by(User, email: @manager.email) do
        nil -> :created
        user -> if stale?(user, today), do: :reset, else: :fresh
      end
    end)
  end

  defp stale?(%User{inserted_at: created_at}, today) do
    Date.before?(LocalDate.from_utc(created_at), today)
  end

  # Replaces all the data unless `check` returns `:fresh`. Returns its result.
  #
  # Two copies of the app can share the database, for example while a new version
  # replaces the old one. The lock, held until the end of the transaction, makes the
  # second one wait, and its check then finds the data the first one has just created.
  defp reset_when(today, check) do
    replace = fn ->
      Repo.query!("SELECT pg_advisory_xact_lock($1)", [@reset_lock], timeout: @reset_timeout)

      case check.() do
        :fresh -> {:ok, {:fresh, []}}
        result -> {:ok, {result, replace_data!(today)}}
      end
    end

    {:ok, {result, sessions}} = Repo.transact(replace, timeout: @reset_timeout)

    UserAuth.disconnect_sessions(sessions)
    result
  end

  # Returns the sessions of the deleted accounts.
  defp replace_data!(today) do
    Repo.delete_all(Request)
    sessions = Repo.all(from t in UserToken, where: t.context == "session")
    Repo.delete_all(UserToken)
    Repo.delete_all(User)
    create_team!(today)
    sessions
  end

  defp create_team!(today) do
    # Hashing is slow on purpose. The password is public, so once is enough for all.
    hash = Pbkdf2.hash_pwd_salt(@password)

    manager = user!(@manager, nil, hash)
    [ana, carlos, lucia, javier, marta] = Enum.map(employees(), &user!(&1, manager.id, hash))

    request!(ana, :vacaciones, span(today, -14, 5), today, {:approved, manager},
      comment: "¡Que lo disfrutes!"
    )

    request!(carlos, :asuntos_propios, span(today, -7, 1), today, {:approved, manager})
    # Away today, so the calendar has something to say about it.
    request!(lucia, :vacaciones, span(today, -2, 4), today, {:approved, manager})
    request!(marta, :asuntos_propios, span(today, 5, 1), today, {:approved, manager})

    # Two pending requests on overlapping days: the manager sees a warning.
    {carlos_first, _} = carlos_days = span(today, 10, 5)
    request!(carlos, :vacaciones, carlos_days, today)
    request!(javier, :vacaciones, span(carlos_first, 1, 3), today)

    request!(ana, :vacaciones, span(today, 20, 2), today, {:rejected, manager},
      comment: "Coincide con la entrega del proyecto. ¿Puedes moverlo una semana?"
    )

    request!(ana, :vacaciones, span(today, 27, 2), today, {:approved, manager},
      comment: "Perfecto, gracias por cambiarlo."
    )
  end

  # A confirmed user with the demo password.
  defp user!(%{name: name, email: email, role: role}, manager_id, password_hash) do
    {:ok, user} = Accounts.register_user(%{email: email})

    {:ok, user} =
      Accounts.update_user_profile(user, %{name: name, role: role, manager_id: manager_id})

    user
    |> User.confirm_changeset()
    |> Ecto.Changeset.put_change(:hashed_password, password_hash)
    |> Repo.update!()
  end

  # First and last day of a request of `days` working days, starting on the
  # first working day `offset` days from `date`. A request can't cross into the
  # next year, so one that doesn't fit before 31 December starts in January.
  defp span(date, offset, days) do
    first = WorkingDays.next_working_day(Date.add(date, offset))
    last = Enum.reduce(2..days//1, first, fn _, day -> next_working_day_after(day) end)

    if first.year == last.year,
      do: {first, last},
      else: span(Date.new!(last.year, 1, 1), 0, days)
  end

  defp next_working_day_after(day), do: WorkingDays.next_working_day(Date.add(day, 1))

  # Creates the request as if it was made 45 days ago, then reviews it.
  defp request!(user, type, {first, last}, today, review \\ nil, opts \\ []) do
    attrs = %{type: type, start_date: first, end_date: last}
    made_on = Date.add(today, -45)

    case {TimeOff.create_request(Scope.for_user(user), attrs, today: made_on), review} do
      {{:ok, request}, {decision, manager}} ->
        {:ok, _} =
          TimeOff.review_request(Scope.for_user(manager), request.id, decision, %{
            "manager_comment" => opts[:comment]
          })

      {{:ok, _request}, nil} ->
        :ok

      {{:error, changeset}, _review} ->
        Logger.warning("Skipped a demo request for #{user.name}: #{inspect(changeset.errors)}")
    end
  end
end
