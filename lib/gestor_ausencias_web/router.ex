defmodule GestorAusenciasWeb.Router do
  use GestorAusenciasWeb, :router

  import GestorAusenciasWeb.Locale, only: [fetch_locale: 2, fetch_api_locale: 2]
  import GestorAusenciasWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_locale
    plug :fetch_live_flash
    plug :put_root_layout, html: {GestorAusenciasWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
    plug :fetch_api_locale
  end

  scope "/", GestorAusenciasWeb do
    pipe_through :browser

    get "/", PageController, :home
    put "/locale/:locale", LocaleController, :update
  end

  # Read-only JSON API. Authenticated with `Authorization: Bearer <token>`
  # (tokens are created in the account settings), not with the browser session.
  scope "/api", GestorAusenciasWeb.API do
    pipe_through [:api, :require_api_user]

    get "/time_off_requests", TimeOffRequestController, :index
    get "/time_off_requests/:id", TimeOffRequestController, :show
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:gestor_ausencias, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: GestorAusenciasWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", GestorAusenciasWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [GestorAusenciasWeb.Locale, {GestorAusenciasWeb.UserAuth, :require_authenticated}] do
      live "/users/settings", UserLive.Settings, :edit
      live "/users/settings/confirm-email/:token", UserLive.Settings, :confirm_email

      # Time off. ApprovalLive also checks that the user is a manager.
      live "/ausencias", TimeOffLive.Index, :index
      live "/cuadrante", CalendarLive.Index, :index
      live "/aprobaciones", ApprovalLive.Index, :index
    end

    post "/users/update-password", UserSessionController, :update_password
    get "/cuadrante/exportar", CalendarExportController, :index
  end

  scope "/", GestorAusenciasWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [GestorAusenciasWeb.Locale, {GestorAusenciasWeb.UserAuth, :mount_current_scope}] do
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new
    end

    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
