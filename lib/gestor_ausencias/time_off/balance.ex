defmodule GestorAusencias.TimeOff.Balance do
  @moduledoc """
  How many days of one absence type a user has in one year.

  Pending requests already reserve their days, so two pending requests
  can't add up to more than the allowance.
  """

  alias GestorAusencias.TimeOff.AbsenceType

  @enforce_keys [:type, :year, :allowance]
  defstruct [:type, :year, :allowance, approved: 0, pending: 0, available: 0]

  @doc """
  Builds the balance of `type` in `year` from a list of requests
  (structs or maps with `:type`, `:status`, `:start_date` and `:working_days`).
  Requests of other types or years, and rejected or cancelled ones, are ignored.
  """
  def compute(type, year, requests) do
    relevant = Enum.filter(requests, &(&1.type == type and &1.start_date.year == year))
    approved = sum_days(relevant, :approved)
    pending = sum_days(relevant, :pending)
    allowance = AbsenceType.annual_allowance(type)

    %__MODULE__{
      type: type,
      year: year,
      allowance: allowance,
      approved: approved,
      pending: pending,
      available: allowance - approved - pending
    }
  end

  defp sum_days(requests, status) do
    requests
    |> Enum.filter(&(&1.status == status))
    |> Enum.map(& &1.working_days)
    |> Enum.sum()
  end
end
