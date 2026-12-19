defmodule GestorAusenciasWeb.CalendarParams do
  @moduledoc """
  The team calendar's URL parameters: `mes` (`2027-02`), `empleado` (a user id)
  and `tipo` (an absence type). The calendar page and its CSV export both read
  them here, so the export always matches what the page shows.

  Bad or foreign values are ignored: an unknown month, or one outside
  2000-2100, falls back to the current one, and only ids of people in the
  user's team are accepted.
  """

  alias GestorAusencias.TimeOff.AbsenceType

  @doc "The first day of the month in `mes`, or of the month of `today`."
  def month(params, %Date{} = today) do
    with value when is_binary(value) <- params["mes"],
         [year, month] <- String.split(value, "-"),
         {year, ""} when year in 2000..2100 <- Integer.parse(year),
         {month, ""} <- Integer.parse(month),
         {:ok, date} <- Date.new(year, month, 1) do
      date
    else
      _ -> Date.beginning_of_month(today)
    end
  end

  @doc "The `:user_id` and `:type` filters, checked against the team and the known types."
  def filters(params, team) do
    %{user_id: member(params["empleado"], team), type: type(params["tipo"])}
  end

  @doc "Query parameters for a month and filters, without the empty ones."
  def query(%Date{} = month, filters) do
    [
      mes: Calendar.strftime(month, "%Y-%m"),
      empleado: filters.user_id,
      tipo: filters.type
    ]
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
  end

  defp member(value, team) do
    with value when is_binary(value) <- value,
         {id, ""} <- Integer.parse(value),
         true <- Enum.any?(team, &(&1.id == id)) do
      id
    else
      _ -> nil
    end
  end

  # Compare with the known types instead of String.to_atom/1 on user input.
  defp type(value) do
    Enum.find(AbsenceType.keys(), &(to_string(&1) == value))
  end
end
