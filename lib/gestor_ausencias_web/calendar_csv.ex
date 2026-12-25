defmodule GestorAusenciasWeb.CalendarCSV do
  @moduledoc """
  A month of the team calendar as a CSV file: one row per absence, with the
  same people, types and statuses the calendar shows (no comments, which
  the calendar doesn't show either).

  Made to open well in Excel in Spain: `;` between columns (Excel uses `,` for
  decimals there), a UTF-8 byte order mark so accents show correctly, dates as
  dd/mm/yyyy and CRLF line endings. Excel takes that format from the computer's
  region, not from its language, so only the words change with the app's language.

  Cells that start with `=`, `+`, `-` or `@` get a leading `'`, so a name can't
  run as a spreadsheet formula when the file is opened (CSV injection).
  """

  use Gettext, backend: GestorAusencias.Gettext

  import GestorAusenciasWeb.TimeOffComponents,
    only: [month_name: 1, status_label: 1, type_label: 1]

  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.WorkingDays

  @bom "﻿"

  @doc "File name for a month, e.g. `time-off-2027-02.csv`."
  def filename(%Date{} = month),
    do: "#{gettext("time-off")}-#{Calendar.strftime(month, "%Y-%m")}.csv"

  @doc """
  The CSV for the absences of `month` (requests with their user preloaded),
  as iodata. `Working days` is the whole request; the last column counts
  only its working days inside the month.
  """
  def build(absences, %Date{} = month, holidays \\ WorkingDays.holidays()) do
    first = Date.beginning_of_month(month)
    last = Date.end_of_month(month)

    header = [
      gettext("Person"),
      gettext("Type"),
      gettext("Status"),
      gettext("From"),
      gettext("To"),
      gettext("Working days"),
      gettext("Working days in %{month} %{year}",
        month: month_name(month.month),
        year: month.year
      )
    ]

    rows =
      absences
      |> Enum.sort_by(&{User.display_name(&1.user), Date.to_iso8601(&1.start_date)})
      |> Enum.map(fn absence ->
        [
          User.display_name(absence.user),
          type_label(absence.type),
          status_label(absence.status),
          format_date(absence.start_date),
          format_date(absence.end_date),
          absence.working_days,
          WorkingDays.count(
            Enum.max([absence.start_date, first], Date),
            Enum.min([absence.end_date, last], Date),
            holidays
          )
        ]
      end)

    [@bom | Enum.map([header | rows], &line/1)]
  end

  defp line(fields), do: [Enum.map_join(fields, ";", &cell/1), "\r\n"]

  defp cell(value) when is_integer(value), do: Integer.to_string(value)

  defp cell(value) when is_binary(value) do
    value = if String.starts_with?(value, ["=", "+", "-", "@"]), do: "'" <> value, else: value

    if String.contains?(value, [";", "\"", "\n", "\r"]) do
      ~s(") <> String.replace(value, ~s("), ~s("")) <> ~s(")
    else
      value
    end
  end

  defp format_date(%Date{} = date), do: Calendar.strftime(date, "%d/%m/%Y")
end
