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

# The app is in English and Spanish. See `GestorAusencias.Gettext` for the texts and
# `GestorAusenciasWeb.Locale` for how each visitor gets their language.
config :gestor_ausencias, GestorAusencias.Gettext,
  default_locale: "en",
  locales: ~w(en es)

# Time-off rules. Edit them here. The names are in English: add the Spanish ones to
# priv/gettext/config.pot and priv/gettext/es/LC_MESSAGES/config.po.
#
# * `absence_types` - each type has a yearly allowance and a maximum number
#   of consecutive working days per request. Adding a type here also adds
#   it to the request form.
# * `holidays` - Spanish national public holidays ("fiestas nacionales").
#   Regional and local holidays differ per comunidad autonoma and town:
#   add yours to the list.
config :gestor_ausencias, GestorAusencias.TimeOff,
  absence_types: [
    vacaciones: [label: "Vacation", annual_allowance: 23, max_consecutive_days: 15],
    asuntos_propios: [label: "Personal leave", annual_allowance: 2, max_consecutive_days: 2]
  ],
  holidays: [
    {~D[2026-01-01], "New Year's Day"},
    {~D[2026-01-06], "Epiphany"},
    {~D[2026-04-03], "Good Friday"},
    {~D[2026-05-01], "Labour Day"},
    {~D[2026-08-15], "Assumption of Mary"},
    {~D[2026-10-12], "National Day of Spain"},
    {~D[2026-11-01], "All Saints' Day"},
    {~D[2026-12-06], "Constitution Day"},
    {~D[2026-12-08], "Immaculate Conception"},
    {~D[2026-12-25], "Christmas Day"},
    {~D[2027-01-01], "New Year's Day"},
    {~D[2027-01-06], "Epiphany"},
    {~D[2027-03-26], "Good Friday"},
    {~D[2027-05-01], "Labour Day"},
    {~D[2027-08-15], "Assumption of Mary"},
    {~D[2027-10-12], "National Day of Spain"},
    {~D[2027-11-01], "All Saints' Day"},
    {~D[2027-12-06], "Constitution Day"},
    {~D[2027-12-08], "Immaculate Conception"},
    {~D[2027-12-25], "Christmas Day"}
  ]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
