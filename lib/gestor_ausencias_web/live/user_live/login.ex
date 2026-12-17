defmodule GestorAusenciasWeb.UserLive.Login do
  use GestorAusenciasWeb, :live_view

  alias GestorAusencias.{Accounts, Demo}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} width={:narrow}>
      <div class="space-y-6">
        <div class="text-center">
          <h1 class="text-2xl font-semibold tracking-tight">
            <%= if @current_scope do %>
              Confirma que eres tú
            <% else %>
              Inicia sesión
            <% end %>
          </h1>
          <p class="mt-2 text-sm text-base-content/60">
            <%= if @current_scope do %>
              Para cambiar datos sensibles de tu cuenta, vuelve a identificarte.
            <% else %>
              Las cuentas las crea el equipo de Recursos Humanos.
            <% end %>
          </p>
        </div>

        <div class="space-y-5 rounded-box border border-base-300 bg-base-100 p-6 shadow-sm">
          <.form
            :let={f}
            for={@form}
            id="login_form_password"
            action={~p"/users/log-in"}
            phx-submit="submit_password"
            phx-trigger-action={@trigger_submit}
          >
            <.input
              readonly={!!@current_scope}
              field={f[:email]}
              type="email"
              label="Correo electrónico"
              autocomplete="username"
              spellcheck="false"
              required
              phx-mounted={JS.focus()}
            />
            <.input
              field={@form[:password]}
              type="password"
              label="Contraseña"
              autocomplete="current-password"
              spellcheck="false"
            />
            <.button class="btn btn-primary w-full" name={@form[:remember_me].name} value="true">
              Entrar y recordarme
            </.button>
            <.button class="btn btn-primary btn-soft mt-2 w-full">
              Entrar solo esta vez
            </.button>
          </.form>

          <div class="divider text-xs text-base-content/50">o sin contraseña</div>

          <.form
            :let={f}
            for={@form}
            id="login_form_magic"
            action={~p"/users/log-in"}
            phx-submit="submit_magic"
          >
            <.input
              readonly={!!@current_scope}
              field={f[:email]}
              type="email"
              label="Correo electrónico"
              autocomplete="username"
              spellcheck="false"
              required
            />
            <.button class="btn w-full">
              <.icon name="hero-envelope" class="size-4" /> Enviarme un enlace de acceso
            </.button>
          </.form>

          <p :if={local_mail_adapter?()} class="text-xs text-base-content/60">
            En desarrollo los correos no se envían: los verás en <.link
              href="/dev/mailbox"
              class="font-medium underline"
            >el buzón local</.link>.
          </p>
        </div>

        <div
          :if={Demo.enabled?() && !@current_scope}
          id="demo-accounts"
          class="rounded-box border border-dashed border-primary/40 bg-primary/5 p-5 text-sm"
        >
          <p class="font-semibold text-primary">Cuentas de demostración</p>
          <p class="mt-1 text-base-content/70">
            Contraseña para todas: <code class="font-mono font-medium">{Demo.password()}</code>
          </p>
          <ul class="mt-3 space-y-1.5">
            <li
              :for={account <- [Demo.manager() | Demo.employees()]}
              class="flex justify-between gap-3"
            >
              <span class="font-mono text-xs leading-5">{account.email}</span>
              <span class="text-xs text-base-content/60">
                {account.name}{if account.role == :manager, do: " · responsable"}
              </span>
            </li>
          </ul>
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    email =
      Phoenix.Flash.get(socket.assigns.flash, :email) ||
        get_in(socket.assigns, [:current_scope, Access.key(:user), Access.key(:email)])

    form = to_form(%{"email" => email}, as: "user")

    {:ok, assign(socket, form: form, trigger_submit: false, page_title: "Iniciar sesión")}
  end

  @impl true
  def handle_event("submit_password", _params, socket) do
    {:noreply, assign(socket, :trigger_submit, true)}
  end

  def handle_event("submit_magic", %{"user" => %{"email" => email}}, socket) do
    if user = Accounts.get_user_by_email(email) do
      Accounts.deliver_login_instructions(
        user,
        &url(~p"/users/log-in/#{&1}")
      )
    end

    info = "Si tu correo está registrado, recibirás en breve un enlace para entrar."

    {:noreply,
     socket
     |> put_flash(:info, info)
     |> push_navigate(to: ~p"/users/log-in")}
  end

  defp local_mail_adapter? do
    Application.get_env(:gestor_ausencias, GestorAusencias.Mailer)[:adapter] ==
      Swoosh.Adapters.Local
  end
end
