defmodule GestorAusencias.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      GestorAusenciasWeb.Telemetry,
      GestorAusencias.Repo,
      {DNSCluster, query: Application.get_env(:gestor_ausencias, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: GestorAusencias.PubSub},
      # Start a worker by calling: GestorAusencias.Worker.start_link(arg)
      # {GestorAusencias.Worker, arg},
      # Start to serve requests, typically the last entry
      GestorAusenciasWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: GestorAusencias.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    GestorAusenciasWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
