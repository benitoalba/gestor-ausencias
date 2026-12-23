defmodule GestorAusencias.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children =
      [
        GestorAusenciasWeb.Telemetry,
        GestorAusencias.Repo,
        # Before the endpoint, so no page is served with an old database.
        {Ecto.Migrator,
         repos: Application.fetch_env!(:gestor_ausencias, :ecto_repos),
         skip: not Application.get_env(:gestor_ausencias, :migrate_on_start, false)},
        {DNSCluster,
         query: Application.get_env(:gestor_ausencias, :dns_cluster_query) || :ignore},
        {Phoenix.PubSub, name: GestorAusencias.PubSub},
        GestorAusenciasWeb.Endpoint
      ] ++ demo_children()

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: GestorAusencias.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # The public demo resets its data once a day. It starts after the endpoint,
  # which it uses to disconnect the pages of the accounts it deletes.
  defp demo_children do
    if GestorAusencias.Demo.public?(), do: [GestorAusencias.Demo.DailyReset], else: []
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    GestorAusenciasWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
