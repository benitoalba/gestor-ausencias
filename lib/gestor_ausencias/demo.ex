defmodule GestorAusencias.Demo do
  @moduledoc """
  Demo accounts created by `priv/repo/seeds.exs` and listed on the login
  page when `config :gestor_ausencias, :demo_accounts, true` (dev only).

  The names are fictional and the emails use the reserved example.com domain.
  """

  @password "vacaciones2027"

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

  @doc "True when the login page should list the demo accounts."
  def enabled?, do: Application.get_env(:gestor_ausencias, :demo_accounts, false)
end
