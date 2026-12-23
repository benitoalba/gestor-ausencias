import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/gestor_ausencias start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :gestor_ausencias, GestorAusenciasWeb.Endpoint, server: true
end

config :gestor_ausencias, GestorAusenciasWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# DEMO_MODE=true runs the app as a public demo: demo accounts with one-click
# login, account email and password locked, data reset daily.
# See GestorAusencias.Demo.
if config_env() != :test and System.get_env("DEMO_MODE") in ~w(true 1) do
  config :gestor_ausencias, demo_accounts: true, public_demo: true
end

# MIGRATE_ON_START=true runs the database migrations when the app starts, for hosts
# that can't run `bin/migrate` before a deploy. If one fails, the app doesn't start.
if System.get_env("MIGRATE_ON_START") in ~w(true 1) do
  config :gestor_ausencias, migrate_on_start: true
end

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :gestor_ausencias, GestorAusenciasWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        # Gettext translations
        ~r"priv/gettext/.*\.po$"E,
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/gestor_ausencias_web/router\.ex$"E,
        ~r"lib/gestor_ausencias_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  # Hosted databases such as Neon give a URL ending in `?sslmode=require`.
  # Ecto doesn't read those parameters, so turn them into the `ssl` option
  # (which verifies the server certificate) and drop them from the URL.
  database_uri = URI.parse(database_url)
  url_params = URI.decode_query(database_uri.query || "")

  ssl? =
    url_params["sslmode"] in ~w(require verify-ca verify-full) or
      System.get_env("DATABASE_SSL") in ~w(true 1)

  config :gestor_ausencias, GestorAusencias.Repo,
    ssl: ssl?,
    url: URI.to_string(%{database_uri | query: nil}),
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # On a small shared CPU the first connections after start-up can take a few
    # seconds, so let requests wait for them instead of failing.
    queue_target: 5_000,
    queue_interval: 10_000,
    # Check idle connections every 30 seconds instead of every second. Free hosting
    # and databases limit traffic, and here it would be mostly these checks.
    idle_interval: 30_000,
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  # Render sets RENDER_EXTERNAL_HOSTNAME to the address it gave the app.
  host =
    System.get_env("PHX_HOST") || System.get_env("RENDER_EXTERNAL_HOSTNAME") || "example.com"

  config :gestor_ausencias, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :gestor_ausencias, GestorAusenciasWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :gestor_ausencias, GestorAusenciasWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :gestor_ausencias, GestorAusenciasWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # No email provider is set up yet, so emails are written to the log instead
  # of being sent. To send real emails, replace this with a provider's adapter.
  config :gestor_ausencias, GestorAusencias.Mailer, adapter: Swoosh.Adapters.Logger

  # ## Configuring the mailer
  #
  # In production you need to configure the mailer to use a different adapter.
  # Here is an example configuration for Mailgun:
  #
  #     config :gestor_ausencias, GestorAusencias.Mailer,
  #       adapter: Swoosh.Adapters.Mailgun,
  #       api_key: System.get_env("MAILGUN_API_KEY"),
  #       domain: System.get_env("MAILGUN_DOMAIN")
  #
  # Most non-SMTP adapters require an API client. Swoosh supports Req, Hackney,
  # and Finch out-of-the-box. This configuration is typically done at
  # compile-time in your config/prod.exs:
  #
  #     config :swoosh, :api_client, Swoosh.ApiClient.Req
  #
  # See https://swoosh.hexdocs.pm/Swoosh.html#module-installation for details.
end
