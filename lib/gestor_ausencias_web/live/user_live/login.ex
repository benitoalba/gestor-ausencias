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
          <p class="mt-2 text-sm text-base-content/65">
            <%= if @current_scope do %>
              Para cambiar datos sensibles de tu cuenta, vuelve a identificarte.
            <% else %>
              Las cuentas las crea el equipo de Recursos Humanos.
            <% end %>
          </p>
        </div>

        <.demo_accounts
          :if={@demo_accounts != []}
          accounts={@demo_accounts}
          confirm={@current_scope != nil}
        />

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

          <%= unless @public_demo? do %>
            <div class="divider text-xs text-base-content/65">o sin contraseña</div>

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
          <% end %>

          <p :if={local_mail_adapter?()} class="text-xs text-base-content/65">
            En desarrollo los correos no se envían: los verás en <.link
              href="/dev/mailbox"
              class="font-medium underline"
            >el buzón local</.link>.
          </p>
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

    {:ok,
     assign(socket,
       form: form,
       trigger_submit: false,
       demo_accounts: demo_accounts_for(socket.assigns.current_scope),
       public_demo?: Demo.public?(),
       page_title: "Iniciar sesión"
     )}
  end

  @impl true
  def handle_event("submit_password", _params, socket) do
    {:noreply, assign(socket, :trigger_submit, true)}
  end

  def handle_event("submit_magic", _params, socket) when socket.assigns.public_demo? do
    {:noreply,
     put_toast(socket, :error, "En la demo no se envían correos: entra con contraseña.")}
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
     |> put_toast(:info, info)
     |> push_navigate(to: ~p"/users/log-in")}
  end

  # Everyone, or only the account that has to confirm who it is: a visitor who
  # came in with one click may not know that there is a password.
  defp demo_accounts_for(scope) do
    cond do
      not Demo.enabled?() -> []
      scope -> Enum.filter(Demo.accounts(), &(&1.email == scope.user.email))
      true -> Demo.accounts()
    end
  end

  attr :accounts, :list, required: true
  attr :confirm, :boolean, required: true

  # Demo accounts, each with a button that logs in with the demo password.
  defp demo_accounts(assigns) do
    ~H"""
    <section
      id="demo-accounts"
      class="rounded-box border border-dashed border-accent/40 bg-accent/5 p-5 text-sm"
    >
      <h2 class="font-semibold text-accent">
        {if @confirm, do: "Cuenta de demostración", else: "Cuentas de demostración"}
      </h2>
      <p class="mt-1 text-base-content/70">
        {if @confirm,
          do: "Confírmalo con un clic, o escribe la contraseña",
          else: "Entra con un clic, o escribe el correo con la contraseña"} <code class="font-mono font-medium">{Demo.password()}</code>.
      </p>
      <ul class="mt-3 divide-y divide-accent/10">
        <li :for={account <- @accounts} class="flex items-center justify-between gap-3 py-2">
          <div class="min-w-0">
            <p class="font-medium">
              {account.name}
              <span :if={account.role == :manager} class="font-normal text-base-content/65">
                · responsable
              </span>
            </p>
            <p class="truncate font-mono text-xs text-base-content/65">{account.email}</p>
          </div>
          <.form
            for={%{}}
            as={:user}
            id={"demo-login-#{handle(account.email)}"}
            action={~p"/users/log-in"}
          >
            <.input type="hidden" name="user[email]" value={account.email} />
            <.input type="hidden" name="user[password]" value={Demo.password()} />
            <.button
              class="btn btn-accent btn-soft btn-sm transition hover:-translate-y-px"
              aria-label={"Entrar como #{account.name}"}
            >
              Entrar
            </.button>
          </.form>
        </li>
      </ul>
      <p :if={Demo.public?()} id="demo-reset-note" class="mt-3 text-xs text-base-content/65">
        Es una demo pública: cada día los datos vuelven a su estado inicial.
      </p>
    </section>
    """
  end

  defp handle(email), do: email |> String.split("@") |> hd()

  defp local_mail_adapter? do
    Application.get_env(:gestor_ausencias, GestorAusencias.Mailer)[:adapter] ==
      Swoosh.Adapters.Local
  end
end
