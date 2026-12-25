defmodule GestorAusencias.TimeOff.AbsenceType do
  @moduledoc """
  The absence types and their rules, read from `config/config.exs`
  (`config :gestor_ausencias, GestorAusencias.TimeOff, absence_types: ...`).

  The list is read at compile time because `Ecto.Enum` needs the
  allowed values when the schema is compiled.
  """

  @types Application.compile_env!(:gestor_ausencias, [GestorAusencias.TimeOff, :absence_types])

  @doc "All type keys, in the configured order (e.g. `[:vacaciones, :asuntos_propios]`)."
  def keys, do: Keyword.keys(@types)

  @doc "The type's name for people, in the current language."
  def label(type), do: Gettext.dgettext(GestorAusencias.Gettext, "config", fetch!(type, :label))

  @doc "Working days per calendar year."
  def annual_allowance(type), do: fetch!(type, :annual_allowance)

  @doc "Maximum working days a single request of this type may span."
  def max_consecutive_days(type), do: fetch!(type, :max_consecutive_days)

  @doc "`{label, key}` pairs for a `<select>`."
  def options, do: Enum.map(keys(), &{label(&1), &1})

  defp fetch!(type, key) do
    @types |> Keyword.fetch!(type) |> Keyword.fetch!(key)
  end
end
