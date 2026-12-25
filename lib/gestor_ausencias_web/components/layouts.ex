defmodule GestorAusenciasWeb.Layouts do
  @moduledoc """
  Layouts: the HTML skeleton (`root.html.heex`) and the app shell with
  the navigation bar.
  """
  use GestorAusenciasWeb, :html

  alias GestorAusencias.Accounts.User

  embed_templates "layouts/*"

  @doc """
  The app shell: top bar with navigation (when logged in), page content
  and flash messages.

  ## Examples

      <Layouts.app flash={@flash} current_scope={@current_scope} active={:requests}>
        <h1>Content</h1>
      </Layouts.app>
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :active, :atom,
    default: nil,
    values: [nil, :requests, :calendar, :approvals],
    doc: "the highlighted navigation item"

  attr :width, :atom, default: :default, values: [:narrow, :default, :wide]

  slot :inner_block, required: true

  def app(assigns) do
    assigns = assign(assigns, :nav_items, nav_items(assigns.current_scope))

    ~H"""
    <header class="sticky top-0 z-30 border-b border-base-300 bg-base-200/85 backdrop-blur">
      <div class="mx-auto flex h-16 max-w-7xl items-center gap-2 px-4 sm:px-6 md:gap-6 lg:px-8">
        <.link
          id="home-link"
          navigate={if @current_scope, do: ~p"/ausencias", else: ~p"/users/log-in"}
          class="flex shrink-0 items-center gap-2.5 font-semibold tracking-tight"
          aria-label={gettext("Leavebird, time-off manager")}
        >
          <img src={~p"/images/logo.webp"} alt="" width="40" height="40" class="size-10 dark:hidden" />
          <img
            src={~p"/images/logo-dark.webp"}
            alt=""
            width="40"
            height="40"
            class="hidden size-10 dark:block"
          />
          <%!-- Signed in, the menu needs the room from tablet to laptop width. --%>
          <span class={["whitespace-nowrap leading-tight", @current_scope && "sm:hidden lg:block"]}>
            <span class="block">Leavebird</span>
            <%!-- Four buttons don't leave room for this line on the smallest phones. --%>
            <span class={[
              "block text-xs font-normal tracking-normal text-base-content/65",
              @current_scope && "max-[22rem]:hidden"
            ]}>
              {gettext("Time-off manager")}
            </span>
          </span>
        </.link>

        <nav
          :if={@nav_items != []}
          class="hidden items-center gap-1 sm:flex"
          aria-label={gettext("Main")}
        >
          <.nav_link
            :for={item <- @nav_items}
            id={"nav-#{item.key}"}
            navigate={item.path}
            icon={item.icon}
            active={@active == item.key}
          >
            {item.label}
          </.nav_link>
        </nav>

        <div class="ml-auto flex items-center gap-1 md:gap-3">
          <div :if={@current_scope} class="hidden items-center gap-2.5 lg:flex">
            <.avatar user={@current_scope.user} size={:sm} />
            <div class="leading-tight">
              <p id="current-user-name" class="text-sm font-medium">
                {User.display_name(@current_scope.user)}
              </p>
              <p class="text-xs text-base-content/65">
                {role_label(@current_scope.user.role)}
              </p>
            </div>
          </div>
          <.language_button />
          <button
            type="button"
            id="theme-toggle"
            phx-click={JS.dispatch("phx:toggle-theme")}
            class="rounded-lg p-2 text-base-content/65 transition hover:bg-base-300/60 hover:text-base-content"
            title={gettext("Light or dark theme")}
          >
            <.icon name="hero-moon" class="size-5 dark:hidden" />
            <.icon name="hero-sun" class="hidden size-5 dark:block" />
            <span class="sr-only">{gettext("Switch between light and dark theme")}</span>
          </button>
          <.link
            :if={@current_scope}
            href={~p"/users/settings"}
            class="rounded-lg p-2 text-base-content/65 transition hover:bg-base-300/60 hover:text-base-content"
            title={gettext("Settings")}
          >
            <.icon name="hero-cog-6-tooth" class="size-5" />
            <span class="sr-only">{gettext("Settings")}</span>
          </.link>
          <.link
            :if={@current_scope}
            href={~p"/users/log-out"}
            method="delete"
            id="log-out"
            class="rounded-lg p-2 text-base-content/65 transition hover:bg-base-300/60 hover:text-base-content"
            title={gettext("Log out")}
          >
            <.icon name="hero-arrow-right-start-on-rectangle" class="size-5" />
            <span class="sr-only">{gettext("Log out")}</span>
          </.link>
        </div>
      </div>
    </header>

    <main class={[
      "mx-auto px-4 py-8 sm:px-6 lg:px-8",
      @nav_items != [] && "pb-28 sm:pb-8",
      @width == :narrow && "max-w-md",
      @width == :default && "max-w-5xl",
      @width == :wide && "max-w-7xl"
    ]}>
      {render_slot(@inner_block)}
    </main>

    <%!-- On phones the sections move to a tab bar at the bottom, with labels. --%>
    <nav
      :if={@nav_items != []}
      id="tab-bar"
      class="fixed inset-x-0 bottom-0 z-30 flex border-t border-base-300 bg-base-100/95 pb-[env(safe-area-inset-bottom)] backdrop-blur sm:hidden"
      aria-label={gettext("Main")}
    >
      <.link
        :for={item <- @nav_items}
        id={"tab-#{item.key}"}
        navigate={item.path}
        aria-current={@active == item.key && "page"}
        class={[
          "flex flex-1 flex-col items-center gap-0.5 pt-2 pb-1.5 text-[11px] font-medium transition",
          @active == item.key && "text-accent",
          @active != item.key && "text-base-content/65"
        ]}
      >
        <.icon name={item.icon} class="size-6" />
        {item.label}
      </.link>
    </nav>

    <.flash_group flash={@flash} />
    """
  end

  # Shows the other language, written in that language: whoever needs the button may
  # not read the one on screen.
  defp language_button(assigns) do
    assigns =
      assign(
        assigns,
        case Locale.current() do
          "es" -> %{locale: "en", title: "View in English"}
          _ -> %{locale: "es", title: "Ver en español"}
        end
      )

    ~H"""
    <.link
      id="language"
      href={~p"/locale/#{@locale}"}
      method="put"
      lang={@locale}
      title={@title}
      class="grid size-9 place-items-center rounded-lg text-sm font-semibold text-base-content/65 transition hover:bg-base-300/60 hover:text-base-content"
    >
      <span aria-hidden="true">{String.upcase(@locale)}</span>
      <span class="sr-only">{@title}</span>
    </.link>
    """
  end

  # The app's sections; "Approvals" only for managers.
  defp nav_items(%{user: %User{} = user}) do
    [
      %{
        key: :requests,
        label: gettext("My time off"),
        icon: "hero-calendar-days",
        path: ~p"/ausencias"
      },
      %{
        key: :calendar,
        label: gettext("Calendar"),
        icon: "hero-table-cells",
        path: ~p"/cuadrante"
      },
      User.manager?(user) &&
        %{
          key: :approvals,
          label: gettext("Approvals"),
          icon: "hero-check-badge",
          path: ~p"/aprobaciones"
        }
    ]
    |> Enum.filter(& &1)
  end

  defp nav_items(_scope), do: []

  attr :navigate, :string, required: true
  attr :icon, :string, required: true
  attr :active, :boolean, default: false
  attr :id, :string, required: true
  slot :inner_block, required: true

  defp nav_link(assigns) do
    ~H"""
    <.link
      id={@id}
      navigate={@navigate}
      aria-current={@active && "page"}
      class={[
        "flex items-center gap-2 whitespace-nowrap rounded-lg px-2.5 py-2 text-sm font-medium transition",
        @active && "bg-accent/10 text-accent",
        !@active && "text-base-content/70 hover:bg-base-300/60 hover:text-base-content"
      ]}
    >
      <.icon name={@icon} class="size-5" />
      {render_slot(@inner_block)}
    </.link>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end
end
