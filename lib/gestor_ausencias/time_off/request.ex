defmodule GestorAusencias.TimeOff.Request do
  @moduledoc """
  A time-off request ("solicitud de ausencia").

  Lifecycle: `:pending` -> `:approved` | `:rejected` (by the user's manager),
  or `:pending` -> `:cancelled` (by the employee). Undoing a decision takes an
  approved or rejected request back to `:pending`.
  """
  use Ecto.Schema
  use Gettext, backend: GestorAusencias.Gettext
  import Ecto.Changeset

  alias GestorAusencias.Accounts.User
  alias GestorAusencias.LocalDate
  alias GestorAusencias.TimeOff.{AbsenceType, Balance, WorkingDays}

  @statuses [:pending, :approved, :rejected, :cancelled]
  @active_statuses [:pending, :approved]

  schema "time_off_requests" do
    field :type, Ecto.Enum, values: AbsenceType.keys()
    field :start_date, :date
    field :end_date, :date
    field :working_days, :integer
    field :status, Ecto.Enum, values: @statuses, default: :pending
    field :employee_comment, :string
    field :manager_comment, :string
    field :reviewed_at, :utc_datetime

    belongs_to :user, User
    belongs_to :reviewed_by, User

    timestamps(type: :utc_datetime)
  end

  @doc "Statuses that block the dates and count against the balance."
  def active_statuses, do: @active_statuses

  @doc """
  Changeset for a new request.

  `user_id` is never cast: the context sets it from the logged-in user.

  ## Options

    * `:today` - the current date, so tests can freeze time (default: today in Spain).
    * `:holidays` - the holiday map (default: `WorkingDays.holidays/0`).
    * `:active_requests` - the user's pending and approved requests, used to
      check overlaps and the remaining balance.
  """
  def create_changeset(request, attrs, opts \\ []) do
    today = Keyword.get_lazy(opts, :today, &LocalDate.today/0)
    holidays = Keyword.get_lazy(opts, :holidays, &WorkingDays.holidays/0)
    active_requests = Keyword.get(opts, :active_requests, [])

    request
    |> cast(attrs, [:type, :start_date, :end_date, :employee_comment])
    |> validate_required([:type, :start_date, :end_date])
    |> validate_length(:employee_comment, max: 500)
    |> validate_not_in_past(today)
    |> validate_year_with_holidays(holidays)
    |> validate_date_order()
    |> validate_same_year()
    |> put_working_days(holidays)
    |> validate_max_consecutive_days()
    |> validate_no_overlap(
      active_requests,
      dgettext_noop("errors", "overlaps with your request from %{from} to %{to}")
    )
    |> validate_balance(
      active_requests,
      dngettext_noop(
        "errors",
        "you only have 1 day of %{type} left in %{year}, and this request takes %{days}",
        "you only have %{count} days of %{type} left in %{year}, and this request takes %{days}"
      )
    )
    |> check_constraint(:end_date,
      name: :end_date_not_before_start_date,
      message: dgettext_noop("errors", "must be on or after the start date")
    )
    |> exclusion_constraint(:start_date,
      name: :time_off_requests_no_overlap,
      message:
        dgettext_noop("errors", "overlaps with another pending or approved request of yours")
    )
  end

  @doc """
  Changeset for a manager's decision (`:approved` or `:rejected`).
  Only pending requests can be reviewed, and a rejection needs a reason.
  """
  def review_changeset(%__MODULE__{} = request, decision, attrs, %User{} = reviewer)
      when decision in [:approved, :rejected] do
    request
    |> cast(attrs, [:manager_comment])
    |> validate_length(:manager_comment, max: 500)
    |> put_change(:status, decision)
    |> put_change(:reviewed_by_id, reviewer.id)
    |> put_change(:reviewed_at, DateTime.utc_now(:second))
    |> validate_rejection_reason(decision)
    |> validate_still_pending(request)
  end

  defp validate_rejection_reason(changeset, :rejected) do
    validate_required(changeset, [:manager_comment],
      message: dgettext_noop("errors", "give a reason for the rejection")
    )
  end

  defp validate_rejection_reason(changeset, :approved), do: changeset

  @doc """
  Changeset for a manager undoing their decision: the request is pending again.

  An approved request never stopped counting, but a rejected one gave its days
  back, and the employee may have asked for others since then. So its overlap and
  balance are checked again, as for a new request.

  Takes `:today` and `:active_requests`, like `create_changeset/3`.
  """
  def reopen_changeset(%__MODULE__{} = request, opts \\ []) do
    today = Keyword.get_lazy(opts, :today, &LocalDate.today/0)
    active_requests = Keyword.get(opts, :active_requests, [])

    request
    |> change(status: :pending, manager_comment: nil, reviewed_by_id: nil, reviewed_at: nil)
    |> validate_decided(request)
    |> validate_not_started(request, today)
    |> validate_days_still_free(request, active_requests)
  end

  @doc "True if undoing the decision on this request is still possible on `today`."
  def reopenable?(%__MODULE__{} = request, today) do
    request.status in [:approved, :rejected] and not started?(request, today)
  end

  # On the first day a wrong decision can still be put right.
  defp started?(request, today), do: Date.before?(request.start_date, today)

  defp validate_decided(changeset, %__MODULE__{status: status})
       when status in [:approved, :rejected],
       do: changeset

  defp validate_decided(changeset, _request) do
    add_error(
      changeset,
      :status,
      dgettext_noop("errors", "this decision had already been undone")
    )
  end

  defp validate_not_started(%{valid?: false} = changeset, _request, _today), do: changeset

  defp validate_not_started(changeset, request, today) do
    if started?(request, today),
      do:
        add_error(
          changeset,
          :start_date,
          dgettext_noop("errors", "the time off has already started")
        ),
      else: changeset
  end

  defp validate_days_still_free(changeset, %__MODULE__{status: :rejected}, active_requests) do
    changeset
    |> validate_no_overlap(
      active_requests,
      dgettext_noop("errors", "this person already has another request from %{from} to %{to}")
    )
    |> validate_balance(
      active_requests,
      dngettext_noop(
        "errors",
        "this person only has 1 day of %{type} left in %{year}, and this request takes %{days}",
        "this person only has %{count} days of %{type} left in %{year}, and this request takes %{days}"
      )
    )
  end

  defp validate_days_still_free(changeset, _request, _active_requests), do: changeset

  @doc "Changeset for an employee cancelling their own pending request."
  def cancel_changeset(%__MODULE__{} = request) do
    request
    |> change(status: :cancelled)
    |> validate_still_pending(request)
  end

  @doc "True if the two date ranges share at least one day."
  def overlaps?(%{start_date: s1, end_date: e1}, %{start_date: s2, end_date: e2}) do
    not (Date.before?(e1, s2) or Date.before?(e2, s1))
  end

  ## Validations

  defp validate_not_in_past(changeset, today) do
    validate_change(changeset, :start_date, fn :start_date, start_date ->
      if Date.before?(start_date, today),
        do: [start_date: dgettext_noop("errors", "can't be in the past")],
        else: []
    end)
  end

  # Without that year's holidays, they would count as working days.
  defp validate_year_with_holidays(changeset, holidays) do
    validate_change(changeset, :start_date, fn :start_date, %Date{year: year} ->
      if year in WorkingDays.years(holidays) or changeset.errors[:start_date],
        do: [],
        else: [
          start_date:
            {dgettext_noop("errors", "time off for %{year} can't be requested yet"), year: year}
        ]
    end)
  end

  defp validate_date_order(changeset) do
    with %Date{} = start_date <- get_field(changeset, :start_date),
         %Date{} = end_date <- get_field(changeset, :end_date),
         true <- Date.before?(end_date, start_date) do
      add_error(
        changeset,
        :end_date,
        dgettext_noop("errors", "must be on or after the start date")
      )
    else
      _ -> changeset
    end
  end

  # An end date before the start date has its own message.
  defp validate_same_year(changeset) do
    with nil <- changeset.errors[:end_date],
         %Date{year: start_year} <- get_field(changeset, :start_date),
         %Date{year: end_year} <- get_field(changeset, :end_date),
         true <- start_year != end_year do
      add_error(
        changeset,
        :end_date,
        dgettext_noop("errors", "must be in the same year: split the time off into two requests")
      )
    else
      _ -> changeset
    end
  end

  # working_days is calculated here, never taken from the form.
  defp put_working_days(%{valid?: false} = changeset, _holidays), do: changeset

  defp put_working_days(changeset, holidays) do
    days =
      WorkingDays.count(
        get_field(changeset, :start_date),
        get_field(changeset, :end_date),
        holidays
      )

    changeset = put_change(changeset, :working_days, days)

    if days == 0,
      do:
        add_error(
          changeset,
          :end_date,
          dgettext_noop("errors", "the dates don't include any working days")
        ),
      else: changeset
  end

  defp validate_max_consecutive_days(%{valid?: false} = changeset), do: changeset

  defp validate_max_consecutive_days(changeset) do
    type = get_field(changeset, :type)
    days = get_field(changeset, :working_days)
    max = AbsenceType.max_consecutive_days(type)

    if days > max do
      add_error(
        changeset,
        :end_date,
        dgettext_noop(
          "errors",
          "%{type} allows at most %{max} working days in a row (this request takes %{days})"
        ),
        type: AbsenceType.label(type),
        max: max,
        days: days
      )
    else
      changeset
    end
  end

  # The employee reads these two while asking for days, and the manager while undoing
  # a rejection, so the caller chooses the words.
  defp validate_no_overlap(%{valid?: false} = changeset, _active_requests, _message),
    do: changeset

  defp validate_no_overlap(changeset, active_requests, message) do
    new = %{
      start_date: get_field(changeset, :start_date),
      end_date: get_field(changeset, :end_date)
    }

    case Enum.find(active_requests, &overlaps?(&1, new)) do
      nil ->
        changeset

      existing ->
        add_error(changeset, :start_date, message,
          from: format_date(existing.start_date),
          to: format_date(existing.end_date)
        )
    end
  end

  # "1 Feb 2027" in English, "01/02/2027" in Spanish.
  defp format_date(date), do: Calendar.strftime(date, dgettext("errors", "%-d %b %Y"))

  # The message for one day left and the one for several.
  defp validate_balance(%{valid?: false} = changeset, _active_requests, _messages),
    do: changeset

  defp validate_balance(changeset, active_requests, {one, several}) do
    type = get_field(changeset, :type)
    year = get_field(changeset, :start_date).year
    days = get_field(changeset, :working_days)
    %Balance{available: available} = Balance.compute(type, year, active_requests)

    if days > available do
      add_error(
        changeset,
        :end_date,
        one,
        plural: several,
        count: max(available, 0),
        type: String.downcase(AbsenceType.label(type)),
        year: year,
        days: days
      )
    else
      changeset
    end
  end

  defp validate_still_pending(changeset, %__MODULE__{status: :pending}), do: changeset

  defp validate_still_pending(changeset, _request) do
    add_error(changeset, :status, dgettext_noop("errors", "this request is no longer pending"))
  end
end
