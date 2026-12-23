defmodule GestorAusenciasWeb.UserLive.Settings do
  use GestorAusenciasWeb, :live_view

  on_mount {GestorAusenciasWeb.UserAuth, :require_sudo_mode}

  alias GestorAusencias.Accounts

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <h1 class="text-2xl font-semibold tracking-tight">Ajustes de la cuenta</h1>
      <p class="mt-1 text-sm text-base-content/65">
        Cambia tu correo, tu contraseña y tus tokens de API.
      </p>

      <div class="mt-6 grid items-start gap-4 lg:grid-cols-2">
        <%= if @public_demo? do %>
          <.settings_card id="demo-locked" title="Correo y contraseña" icon="hero-lock-closed">
            <p class="text-sm text-base-content/70">
              En la demo pública no se pueden cambiar el correo ni la contraseña,
              para que las cuentas sigan funcionando para todo el mundo.
            </p>
          </.settings_card>
        <% else %>
          <.settings_card id="email-settings" title="Correo" icon="hero-envelope">
            <.form
              for={@email_form}
              id="email_form"
              phx-submit="update_email"
              phx-change="validate_email"
            >
              <.input
                field={@email_form[:email]}
                type="email"
                label="Correo electrónico"
                autocomplete="username"
                spellcheck="false"
                required
              />
              <.button variant="primary" phx-disable-with="Enviando...">Cambiar correo</.button>
            </.form>
          </.settings_card>

          <.settings_card id="password-settings" title="Contraseña" icon="hero-lock-closed">
            <.form
              for={@password_form}
              id="password_form"
              action={~p"/users/update-password"}
              method="post"
              phx-change="validate_password"
              phx-submit="update_password"
              phx-trigger-action={@trigger_submit}
            >
              <input
                name={@password_form[:email].name}
                type="hidden"
                id="hidden_user_email"
                spellcheck="false"
                value={@current_email}
              />
              <.input
                field={@password_form[:password]}
                type="password"
                label="Nueva contraseña"
                autocomplete="new-password"
                spellcheck="false"
                required
              />
              <.input
                field={@password_form[:password_confirmation]}
                type="password"
                label="Repite la nueva contraseña"
                autocomplete="new-password"
                spellcheck="false"
              />
              <.button variant="primary" phx-disable-with="Guardando...">
                Guardar contraseña
              </.button>
            </.form>
          </.settings_card>
        <% end %>

        <.settings_card
          id="api-access"
          title="Acceso a la API"
          icon="hero-key"
          class={!@public_demo? && "lg:col-span-2"}
        >
          <p class="text-sm text-base-content/70">
            Un token te permite leer tus solicitudes (y, si eres responsable, las de tu equipo)
            desde otras herramientas con <code class="font-mono">GET /api/time_off_requests</code>.
            Caduca a los 90 días y deja de funcionar si cambias de contraseña.
          </p>
          <.button
            id="create-api-token"
            class="btn mt-4"
            phx-click="create_api_token"
            phx-disable-with="Creando..."
          >
            Crear token de API
          </.button>

          <div
            :if={@api_token}
            id="api-token"
            class="mt-4 space-y-2 rounded-box border border-amber-300 bg-amber-50 p-4 text-sm dark:border-amber-400/30 dark:bg-amber-400/10"
          >
            <p class="font-medium text-amber-900 dark:text-amber-200">
              Cópialo ahora: por seguridad no lo volverás a ver.
            </p>
            <code
              id="api-token-value"
              class="block break-all rounded bg-base-100 p-2 font-mono text-xs"
              phx-no-format
            >{@api_token}</code>
            <p class="text-amber-900/80 dark:text-amber-200/80">Ejemplo:</p>
            <code class="block break-all rounded bg-base-100 p-2 font-mono text-xs">
              curl -H "Authorization: Bearer {@api_token}" {url(~p"/api/time_off_requests")}
            </code>
          </div>
        </.settings_card>
      </div>
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :icon, :string, required: true
  attr :class, :any, default: nil
  slot :inner_block, required: true

  defp settings_card(assigns) do
    ~H"""
    <section
      id={@id}
      aria-labelledby={"#{@id}-title"}
      class={["rounded-box border border-base-300 bg-base-100 p-6 shadow-sm", @class]}
    >
      <h2 id={"#{@id}-title"} class="mb-3 flex items-center gap-2 text-base font-semibold">
        <.icon name={@icon} class="size-5 text-accent" /> {@title}
      </h2>
      {render_slot(@inner_block)}
    </section>
    """
  end

  @impl true
  def mount(%{"token" => token}, _session, socket) do
    socket =
      case Accounts.update_user_email(socket.assigns.current_scope.user, token) do
        {:ok, _user} ->
          put_toast(socket, :info, "Correo cambiado.")

        {:error, _} ->
          put_toast(
            socket,
            :error,
            "El enlace para cambiar el correo no es válido o ha caducado."
          )
      end

    {:ok, push_navigate(socket, to: ~p"/users/settings")}
  end

  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    email_changeset = Accounts.change_user_email(user, %{}, validate_unique: false)
    password_changeset = Accounts.change_user_password(user, %{}, hash_password: false)

    socket =
      socket
      |> assign(:current_email, user.email)
      |> assign(:email_form, to_form(email_changeset))
      |> assign(:password_form, to_form(password_changeset))
      |> assign(:trigger_submit, false)
      |> assign(:api_token, nil)
      |> assign(:public_demo?, GestorAusencias.Demo.public?())
      |> assign(:page_title, "Ajustes")

    {:ok, socket}
  end

  @impl true
  def handle_event(event, _params, socket)
      when event in ["update_email", "update_password"] and socket.assigns.public_demo? do
    {:noreply,
     put_toast(socket, :error, "En la demo no se pueden cambiar el correo ni la contraseña.")}
  end

  def handle_event("validate_email", params, socket) do
    %{"user" => user_params} = params

    email_form =
      socket.assigns.current_scope.user
      |> Accounts.change_user_email(user_params, validate_unique: false)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, email_form: email_form)}
  end

  def handle_event("update_email", params, socket) do
    %{"user" => user_params} = params
    user = socket.assigns.current_scope.user
    true = Accounts.sudo_mode?(user)

    case Accounts.change_user_email(user, user_params) do
      %{valid?: true} = changeset ->
        Accounts.deliver_user_update_email_instructions(
          Ecto.Changeset.apply_action!(changeset, :insert),
          user.email,
          &url(~p"/users/settings/confirm-email/#{&1}")
        )

        info = "Te hemos enviado un enlace a la nueva dirección para confirmar el cambio."
        {:noreply, socket |> put_toast(:info, info)}

      changeset ->
        {:noreply, assign(socket, :email_form, to_form(changeset, action: :insert))}
    end
  end

  def handle_event("create_api_token", _params, socket) do
    user = socket.assigns.current_scope.user

    # The page checks this when it opens, but it may have been left open since.
    if Accounts.sudo_mode?(user) do
      {:noreply, assign(socket, :api_token, Accounts.create_user_api_token(user))}
    else
      {:noreply,
       socket
       |> put_toast(:error, "Vuelve a iniciar sesión para crear un token.")
       |> redirect(to: ~p"/users/log-in")}
    end
  end

  def handle_event("validate_password", params, socket) do
    %{"user" => user_params} = params

    password_form =
      socket.assigns.current_scope.user
      |> Accounts.change_user_password(user_params, hash_password: false)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, password_form: password_form)}
  end

  def handle_event("update_password", params, socket) do
    %{"user" => user_params} = params
    user = socket.assigns.current_scope.user
    true = Accounts.sudo_mode?(user)

    case Accounts.change_user_password(user, user_params) do
      %{valid?: true} = changeset ->
        {:noreply, assign(socket, trigger_submit: true, password_form: to_form(changeset))}

      changeset ->
        {:noreply, assign(socket, password_form: to_form(changeset, action: :insert))}
    end
  end
end
