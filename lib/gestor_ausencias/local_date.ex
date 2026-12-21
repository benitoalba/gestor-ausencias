defmodule GestorAusencias.LocalDate do
  @moduledoc """
  The date in mainland Spain, for everything a person reads or picks.

  The server and the database use UTC, which is one hour behind Spain in
  winter and two in summer: just after midnight in Madrid it is still
  yesterday in UTC.

  Elixir has no time zone database of its own. The European Union's rule for
  summer time is short, so it is written here instead of adding a dependency:
  it runs from 01:00 UTC on the last Sunday of March to 01:00 UTC on the last
  Sunday of October.
  """

  @doc "Today's date in Spain."
  def today, do: from_utc(DateTime.utc_now())

  @doc "The date in Spain at a moment given in UTC."
  def from_utc(%DateTime{} = utc) do
    utc |> DateTime.add(utc_offset(utc), :hour) |> DateTime.to_date()
  end

  defp utc_offset(%DateTime{year: year} = utc) do
    summer? =
      not DateTime.before?(utc, clock_change(year, 3)) and
        DateTime.before?(utc, clock_change(year, 10))

    if summer?, do: 2, else: 1
  end

  # 01:00 UTC on the last Sunday of the month.
  defp clock_change(year, month) do
    last_day = year |> Date.new!(month, 1) |> Date.end_of_month()
    last_sunday = Date.add(last_day, -rem(Date.day_of_week(last_day), 7))
    DateTime.new!(last_sunday, ~T[01:00:00])
  end
end
