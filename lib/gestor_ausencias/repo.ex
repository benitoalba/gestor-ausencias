defmodule GestorAusencias.Repo do
  use Ecto.Repo,
    otp_app: :gestor_ausencias,
    adapter: Ecto.Adapters.Postgres
end
