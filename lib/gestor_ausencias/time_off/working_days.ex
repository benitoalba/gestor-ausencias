defmodule GestorAusencias.TimeOff.WorkingDays do
  @moduledoc """
  Working-day arithmetic: Monday to Friday, minus public holidays.

  Pure functions with no database access. The holiday calendar defaults
  to the configured list but can be passed in, which keeps tests independent
  of the configuration.
  """

  @doc """
  Holidays from the configuration, as a map of `Date => name`, with the names in
  the current language.
  """
  def holidays do
    :gestor_ausencias
    |> Application.fetch_env!(GestorAusencias.TimeOff)
    |> Keyword.fetch!(:holidays)
    |> Map.new(fn {date, name} ->
      {date, Gettext.dgettext(GestorAusencias.Gettext, "config", name)}
    end)
  end

  @doc "The years that have holidays configured, in order."
  def years(holidays \\ holidays()) do
    holidays |> Map.keys() |> Enum.map(& &1.year) |> Enum.uniq() |> Enum.sort()
  end

  @doc "True on Saturdays and Sundays."
  def weekend?(%Date{} = date), do: Date.day_of_week(date) in [6, 7]

  @doc "True if `date` is a configured public holiday."
  def holiday?(%Date{} = date, holidays \\ holidays()), do: Map.has_key?(holidays, date)

  @doc "True if people are expected to work on `date`."
  def working_day?(%Date{} = date, holidays \\ holidays()) do
    not weekend?(date) and not holiday?(date, holidays)
  end

  @doc """
  Number of working days between `first` and `last`, both included.

      iex> WorkingDays.count(~D[2027-03-22], ~D[2027-03-28], %{~D[2027-03-26] => "Good Friday"})
      4

  Returns 0 when `last` is before `first`.
  """
  def count(first, last, holidays \\ holidays())

  def count(%Date{} = first, %Date{} = last, holidays) do
    if Date.after?(first, last) do
      0
    else
      first
      |> Date.range(last)
      |> Enum.count(&working_day?(&1, holidays))
    end
  end

  @doc """
  The first working day on or after `date`. Handy for building test data
  and default form values.
  """
  def next_working_day(%Date{} = date, holidays \\ holidays()) do
    if working_day?(date, holidays),
      do: date,
      else: next_working_day(Date.add(date, 1), holidays)
  end
end
