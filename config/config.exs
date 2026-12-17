# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :gestor_ausencias, :scopes,
  user: [
    default: true,
    module: GestorAusencias.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :id,
    schema_table: :users,
    test_data_fixture: GestorAusencias.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :gestor_ausencias,
  ecto_repos: [GestorAusencias.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :gestor_ausencias, GestorAusenciasWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: GestorAusenciasWeb.ErrorHTML, json: GestorAusenciasWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: GestorAusencias.PubSub,
  live_view: [signing_salt: "wJb+H/YL"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :gestor_ausencias, GestorAusencias.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  gestor_ausencias: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.3",
  gestor_ausencias: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# The UI is in Spanish. Ecto's validation messages are translated in
# priv/gettext/es/LC_MESSAGES/errors.po.
config :gestor_ausencias, GestorAusenciasWeb.Gettext,
  default_locale: "es",
  locales: ~w(es en)

# Time-off rules. Edit them here; nothing else needs to change.
#
# * `absence_types` - each type has a yearly allowance and a maximum number
#   of consecutive working days per request. Adding a type here also adds
#   it to the request form.
# * `holidays` - Spanish national public holidays ("fiestas nacionales").
#   Regional and local holidays differ per comunidad autonoma and town:
#   add yours to the list.
config :gestor_ausencias, GestorAusencias.TimeOff,
  absence_types: [
    vacaciones: [label: "Vacaciones", annual_allowance: 23, max_consecutive_days: 15],
    asuntos_propios: [label: "Asuntos propios", annual_allowance: 2, max_consecutive_days: 2]
  ],
  holidays: [
    {~D[2026-01-01], "Año Nuevo"},
    {~D[2026-01-06], "Epifanía del Señor"},
    {~D[2026-04-03], "Viernes Santo"},
    {~D[2026-05-01], "Fiesta del Trabajo"},
    {~D[2026-08-15], "Asunción de la Virgen"},
    {~D[2026-10-12], "Fiesta Nacional de España"},
    {~D[2026-11-01], "Todos los Santos"},
    {~D[2026-12-06], "Día de la Constitución"},
    {~D[2026-12-08], "Inmaculada Concepción"},
    {~D[2026-12-25], "Navidad"},
    {~D[2027-01-01], "Año Nuevo"},
    {~D[2027-01-06], "Epifanía del Señor"},
    {~D[2027-03-26], "Viernes Santo"},
    {~D[2027-05-01], "Fiesta del Trabajo"},
    {~D[2027-08-15], "Asunción de la Virgen"},
    {~D[2027-10-12], "Fiesta Nacional de España"},
    {~D[2027-11-01], "Todos los Santos"},
    {~D[2027-12-06], "Día de la Constitución"},
    {~D[2027-12-08], "Inmaculada Concepción"},
    {~D[2027-12-25], "Navidad"}
  ]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
