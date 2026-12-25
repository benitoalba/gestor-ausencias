defmodule GestorAusenciasWeb.CalendarCSVTest do
  use ExUnit.Case, async: true

  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.Request
  alias GestorAusenciasWeb.CalendarCSV

  @february ~D[2027-02-01]

  setup do
    Gettext.put_locale(GestorAusencias.Gettext, "es")
    :ok
  end

  defp absence(name, attrs \\ []) do
    defaults = %{
      user: %User{name: name},
      type: :vacaciones,
      status: :approved,
      start_date: ~D[2027-02-01],
      end_date: ~D[2027-02-05],
      working_days: 5
    }

    struct!(Request, Map.merge(defaults, Map.new(attrs)))
  end

  # The file without its byte order mark, split into lines.
  defp lines(absences, holidays \\ %{}) do
    absences
    |> CalendarCSV.build(@february, holidays)
    |> IO.iodata_to_binary()
    |> String.trim_leading("﻿")
    |> String.split("\r\n", trim: true)
  end

  test "is a UTF-8, semicolon-separated file with Spanish dates" do
    csv = [absence("Ana Ruiz")] |> CalendarCSV.build(@february, %{}) |> IO.iodata_to_binary()

    assert csv ==
             "﻿Persona;Tipo;Estado;Desde;Hasta;Días laborables;Días laborables en febrero 2027\r\n" <>
               "Ana Ruiz;Vacaciones;Aprobada;01/02/2027;05/02/2027;5;5\r\n"
  end

  test "in English only the words change, not the format" do
    Gettext.put_locale(GestorAusencias.Gettext, "en")

    assert lines([absence("Ana Ruiz")]) == [
             "Person;Type;Status;From;To;Working days;Working days in February 2027",
             "Ana Ruiz;Vacation;Approved;01/02/2027;05/02/2027;5;5"
           ]
  end

  test "lists people alphabetically, then by date" do
    [_header | rows] =
      lines([
        absence("Bea Torres"),
        absence("Ana Ruiz", start_date: ~D[2027-02-15], end_date: ~D[2027-02-15]),
        absence("Ana Ruiz", type: :asuntos_propios, status: :pending)
      ])

    assert Enum.map(rows, &(&1 |> String.split(";") |> Enum.take(3))) == [
             ["Ana Ruiz", "Asuntos propios", "Pendiente"],
             ["Ana Ruiz", "Vacaciones", "Aprobada"],
             ["Bea Torres", "Vacaciones", "Aprobada"]
           ]
  end

  test "counts only the request's working days inside the month" do
    # 28 Jan to 3 Feb: in February only Mon 1, Tue 2 and Wed 3, and the 2nd is a holiday here.
    [_header, row] =
      lines(
        [absence("Ana Ruiz", start_date: ~D[2027-01-28], end_date: ~D[2027-02-03])],
        %{~D[2027-02-02] => "Festivo de prueba"}
      )

    assert row == "Ana Ruiz;Vacaciones;Aprobada;28/01/2027;03/02/2027;5;2"
  end

  test "quotes cells with separators or quotes, and stops formulas from running" do
    [_header, formula, quoted] =
      lines([absence(~s|=HYPERLINK("http://example.com")|), absence(~s|Ruiz; "Ana"|)])

    assert String.starts_with?(formula, ~s|"'=HYPERLINK(""http://example.com"")";|)
    assert String.starts_with?(quoted, ~s|"Ruiz; ""Ana""";|)
  end

  test "names the file after the month" do
    assert CalendarCSV.filename(~D[2027-02-01]) == "ausencias-2027-02.csv"
  end
end
