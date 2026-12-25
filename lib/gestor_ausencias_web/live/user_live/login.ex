defmodule GestorAusenciasWeb.UserLive.Login do
  use GestorAusenciasWeb, :live_view

  alias GestorAusencias.{Accounts, Demo, LocalDate}
  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.{Request, WorkingDays}

  # Made-up absences for the picture of the calendar, with the first and last day
  # counted from this week's Monday. This page is public, so it shows no real data.
  @example [
    {%{id: 1, name: "Ana Ruiz"}, :vacaciones, :approved, 1, 7},
    {%{id: 2, name: "Carlos Martín"}, :vacaciones, :pending, 8, 11},
    {%{id: 3, name: "Lucía Fernández"}, :asuntos_propios, :approved, 3, 3},
    {%{id: 4, name: "Javier Sánchez"}, :vacaciones, :approved, 9, 11}
  ]

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      width={if @current_scope, do: :narrow, else: :default}
    >
      <div class={!@current_scope && "grid items-start gap-8 lg:grid-cols-2 lg:gap-14 lg:pt-14"}>
        <.intro :if={!@current_scope} today={@today} />

        <section class="mx-auto w-full max-w-md rounded-box border border-base-300 bg-base-100 p-6 shadow-sm lg:max-w-none lg:p-8">
          <h1 class="text-2xl font-semibold tracking-tight">
            {if @current_scope, do: gettext("Confirm it's you"), else: gettext("Log in to Leavebird")}
          </h1>
          <p class="mt-1 text-sm text-base-content/65">
            <%= cond do %>
              <% @current_scope -> %>
                {gettext("To change sensitive account details, log in again.")}
              <% @demo_accounts != [] -> %>
                {gettext(
                  "This is a demo: choose an account and log in with one click. Laura approves the requests the others send."
                )}
              <% true -> %>
                {gettext("Accounts are created by the Human Resources team.")}
            <% end %>
          </p>

          <.demo_accounts
            :if={@demo_accounts != []}
            accounts={@demo_accounts}
            confirm={@current_scope != nil}
          />

          <%!-- With one-click accounts the form is the second choice, so it starts
          closed, except after a wrong password. The browser opens and closes it. --%>
          <%= if @demo_accounts != [] and !@current_scope do %>
            <details
              id="login-with-password"
              class="group mt-6 border-t border-base-300 pt-4"
              open={@form[:email].value != nil}
              phx-mounted={JS.ignore_attributes("open")}
            >
              <summary class="flex cursor-pointer list-none items-center justify-between rounded-lg text-sm font-medium [&::-webkit-details-marker]:hidden">
                {gettext("Log in with email and password")}
                <.icon
                  name="hero-chevron-down"
                  class="size-4 text-base-content/65 transition group-open:rotate-180"
                />
              </summary>
              <p class="mt-3 text-sm text-base-content/65">
                <.rich_text text={
                  gettext(
                    "The email is the first name, like *laura@example.com*, and the password for every account is `%{password}`.",
                    password: Demo.password()
                  )
                } />
              </p>
              <.login_forms {forms_assigns(assigns)} />
            </details>
          <% else %>
            <p :if={@demo_accounts != []} class="mt-6 text-sm text-base-content/65">
              <.rich_text text={
                gettext("You can also type the demo password, `%{password}`.",
                  password: Demo.password()
                )
              } />
            </p>
            <.login_forms {forms_assigns(assigns)} />
          <% end %>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp forms_assigns(assigns),
    do: Map.take(assigns, [:form, :current_scope, :trigger_submit, :public_demo?])

  attr :today, Date, required: true

  # What the app is for, with a picture of the calendar where there is room.
  defp intro(assigns) do
    first = Date.beginning_of_week(assigns.today)

    rows =
      for {user, type, status, from, to} <- @example do
        [
          %Request{
            user: struct!(User, user),
            type: type,
            status: status,
            start_date: Date.add(first, from),
            end_date: Date.add(first, to)
          }
        ]
      end

    assigns =
      assign(assigns,
        first: first,
        last: Date.add(first, 13),
        rows: rows,
        holidays: WorkingDays.holidays()
      )

    ~H"""
    <div id="intro" class="mx-auto w-full max-w-md text-center lg:max-w-none lg:text-left">
      <p class="text-3xl font-semibold tracking-tight text-balance lg:text-4xl lg:leading-tight">
        {gettext("Your team's time\u00A0off, all in one place")}
      </p>
      <p class="mt-3 text-pretty text-base-content/70 lg:text-lg">
        {gettext(
          "Request vacation, approve it and see who is away each day on a calendar that updates live."
        )}
      </p>

      <figure
        class="mt-8 hidden rounded-box border border-base-300 bg-base-100 p-5 shadow-sm lg:block"
        aria-hidden="true"
      >
        <figcaption class="mb-3 flex items-baseline justify-between text-sm">
          <span class="font-semibold">{gettext("Team calendar")}</span>
          <span class="text-xs text-base-content/65">{gettext("Example")}</span>
        </figcaption>
        <.mini_calendar
          first={@first}
          last={@last}
          rows={@rows}
          holidays={@holidays}
          today={@today}
        />
        <div class="mt-4 flex flex-wrap items-center gap-x-5 gap-y-2 text-xs text-base-content/70">
          <span class="flex items-center gap-2">
            <span class={["size-3 rounded-sm", type_color(:vacaciones)]}></span> {type_label(
              :vacaciones
            )}
          </span>
          <span class="flex items-center gap-2">
            <span class={["size-3 rounded-sm", type_color(:asuntos_propios)]}></span> {type_label(
              :asuntos_propios
            )}
          </span>
          <span class="flex items-center gap-2">
            <span class="pending-stripes size-3 rounded-sm bg-slate-500"></span> {gettext(
              "Awaiting approval"
            )}
          </span>
        </div>
      </figure>
    </div>
    """
  end

  attr :form, Phoenix.HTML.Form, required: true
  attr :current_scope, :map, required: true
  attr :trigger_submit, :boolean, required: true
  attr :public_demo?, :boolean, required: true

  defp login_forms(assigns) do
    ~H"""
    <div class="mt-4 space-y-5">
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
          label={gettext("Email address")}
          autocomplete="username"
          spellcheck="false"
          required
          phx-mounted={JS.focus()}
        />
        <.input
          field={@form[:password]}
          type="password"
          label={gettext("Password")}
          autocomplete="current-password"
          spellcheck="false"
        />
        <.button class="btn btn-primary w-full" name={@form[:remember_me].name} value="true">
          {gettext("Log in and remember me")}
        </.button>
        <.button class="btn btn-accent btn-soft mt-2 w-full">
          {gettext("Log in only this time")}
        </.button>
      </.form>

      <%= unless @public_demo? do %>
        <div class="divider text-xs text-base-content/65">{gettext("or without a password")}</div>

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
            label={gettext("Email address")}
            autocomplete="username"
            spellcheck="false"
            required
          />
          <.button class="btn w-full">
            <.icon name="hero-envelope" class="size-4" /> {gettext("Email me a log-in link")}
          </.button>
        </.form>
      <% end %>

      <p :if={local_mail_adapter?()} class="text-xs text-base-content/65">
        {gettext("In development emails aren't sent: you can read them in")} <.link
          href="/dev/mailbox"
          class="font-medium underline"
        >{gettext("the local mailbox")}</.link>.
      </p>
    </div>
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
       today: LocalDate.today(),
       page_title: gettext("Log in")
     )}
  end

  @impl true
  def handle_event("submit_password", _params, socket) do
    {:noreply, assign(socket, :trigger_submit, true)}
  end

  def handle_event("submit_magic", _params, socket) when socket.assigns.public_demo? do
    {:noreply,
     put_toast(socket, :error, gettext("The demo doesn't send emails: log in with a password."))}
  end

  def handle_event("submit_magic", %{"user" => %{"email" => email}}, socket) do
    if user = Accounts.get_user_by_email(email) do
      Accounts.deliver_login_instructions(
        user,
        &url(~p"/users/log-in/#{&1}")
      )
    end

    info = gettext("If your email is registered, you will receive a log-in link shortly.")

    {:noreply,
     socket
     |> put_toast(:info, info)
     |> push_navigate(to: ~p"/users/log-in")}
  end

  # Everyone, or only the account that has to confirm who it is: a visitor who
  # came in with one click may not know that there is a password.
  defp demo_accounts_for(scope) do
    cond do
      not Demo.enabled?() ->
        []

      scope ->
        for %{email: email} = a <- Demo.accounts(), email == scope.user.email, do: {a, scope.user}

      true ->
        for {a, id} <- Enum.with_index(Demo.accounts()), do: {a, %User{id: id, name: a.name}}
    end
  end

  attr :accounts, :list, required: true, doc: "each account with the user for its avatar"
  attr :confirm, :boolean, required: true

  # Demo accounts: each one is a button that logs in with the demo password.
  defp demo_accounts(assigns) do
    ~H"""
    <div id="demo-accounts" class="mt-5">
      <ul class={["grid gap-2", length(@accounts) > 1 && "sm:grid-cols-2"]}>
        <li :for={{account, user} <- @accounts}>
          <.form
            for={%{}}
            as={:user}
            id={"demo-login-#{handle(account.email)}"}
            action={~p"/users/log-in"}
          >
            <.input type="hidden" name="user[email]" value={account.email} />
            <.input type="hidden" name="user[password]" value={Demo.password()} />
            <button
              type="submit"
              class="group flex w-full cursor-pointer items-center gap-3 rounded-box border border-base-300 p-3 text-left transition hover:border-accent/50 hover:bg-accent/5"
            >
              <.avatar user={user} />
              <span class="min-w-0 flex-1">
                <span class="block truncate text-sm font-medium">
                  <span class={!@confirm && "sr-only"}>
                    {if @confirm, do: gettext("Continue as"), else: gettext("Log in as")}
                  </span>
                  {account.name}
                </span>
                <span class={[
                  "block text-xs",
                  if(account.role == :manager,
                    do: "font-medium text-accent",
                    else: "text-base-content/65"
                  )
                ]}>
                  {role_label(account.role)}
                </span>
              </span>
              <.icon
                name="hero-arrow-right"
                class={
                  [
                    "size-4 shrink-0 text-base-content/50 transition group-hover:translate-x-0.5 group-hover:text-accent",
                    # Two columns need the room for the names.
                    !@confirm && "sm:hidden"
                  ]
                }
              />
            </button>
          </.form>
        </li>
      </ul>
      <p :if={Demo.public?()} id="demo-reset-note" class="mt-3 text-xs text-base-content/65">
        {gettext("This is a public demo: every day the data goes back to its initial state.")}
      </p>
    </div>
    """
  end

  defp handle(email), do: email |> String.split("@") |> hd()

  defp local_mail_adapter? do
    Application.get_env(:gestor_ausencias, GestorAusencias.Mailer)[:adapter] ==
      Swoosh.Adapters.Local
  end
end
