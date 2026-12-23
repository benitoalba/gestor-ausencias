defmodule GestorAusenciasWeb.TimeOffLive.Index do
  @moduledoc """
  "Mis ausencias": the employee's balance and next absence, the request form
  and the list of their requests. Updates live when their manager reviews a request.
  """
  use GestorAusenciasWeb, :live_view

  alias GestorAusencias.{Accounts, LocalDate, TimeOff}
  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.{AbsenceType, Request, WorkingDays}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:requests}>
      <div class="flex flex-wrap items-end justify-between gap-4">
        <div>
          <h1 class="text-2xl font-semibold tracking-tight">Mis ausencias</h1>
          <p id="approver" class="mt-1 text-sm text-base-content/65">
            <%= cond do %>
              <% @approver -> %>
                Tus solicitudes las aprueba <span class="font-medium text-base-content">{User.display_name(@approver)}</span>.
              <% User.manager?(@current_scope.user) -> %>
                Eres responsable del equipo: tus propias ausencias las gestiona Recursos Humanos.
              <% true -> %>
                No tienes responsable asignado: tus solicitudes quedarán pendientes hasta que Recursos Humanos te asigne uno.
            <% end %>
          </p>
        </div>

        <nav
          class="flex rounded-lg border border-base-300 bg-base-100 p-0.5"
          aria-label="Año del saldo"
        >
          <.link
            :for={year <- @years}
            id={"year-#{year}"}
            patch={~p"/ausencias?#{[anio: year]}"}
            aria-current={year == @year && "true"}
            class={[
              "rounded-md px-3 py-1 text-sm font-medium transition",
              year == @year && "bg-accent/10 text-accent",
              year != @year && "text-base-content/65 hover:text-base-content"
            ]}
          >
            {year}
          </.link>
        </nav>
      </div>

      <section class="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-3" aria-label="Resumen">
        <.balance_card :for={balance <- @balances} balance={balance} />
        <.next_absence_card request={@next_absence} today={@today} />
      </section>

      <div class="mt-8 grid items-start gap-6 lg:grid-cols-5">
        <section
          :if={!can_request?(@current_scope.user)}
          id="no-request-form"
          class="rounded-box border border-base-300 bg-base-100 p-6 shadow-sm lg:col-span-2"
        >
          <h2 class="text-base font-semibold">Tus propias ausencias</h2>
          <p class="mt-1 text-sm text-base-content/65">
            Nadie revisa aquí tus solicitudes: habla con Recursos Humanos para pedir días.
          </p>
          <.button navigate={~p"/aprobaciones"} class="btn btn-primary mt-4 w-full">
            Revisar las de tu equipo
          </.button>
        </section>

        <section
          :if={can_request?(@current_scope.user)}
          class="rounded-box border border-base-300 bg-base-100 p-6 shadow-sm lg:col-span-2"
        >
          <h2 class="text-base font-semibold">Solicitar ausencia</h2>
          <p class="mt-1 text-sm text-base-content/65">
            Solo cuentan los días laborables: no los fines de semana ni los festivos.
          </p>

          <.form
            for={@form}
            id="request-form"
            class="mt-4"
            phx-change="validate"
            phx-submit="save"
          >
            <.input field={@form[:type]} type="select" label="Tipo" options={@type_options} />
            <div class="grid grid-cols-2 gap-3">
              <.input
                field={@form[:start_date]}
                type="date"
                label="Desde"
                min={Date.to_iso8601(@today)}
                max={@last_day}
              />
              <.input
                field={@form[:end_date]}
                type="date"
                label="Hasta"
                min={Date.to_iso8601(@today)}
                max={@last_day}
              />
            </div>
            <.input
              field={@form[:employee_comment]}
              type="textarea"
              label="Comentario (opcional)"
              placeholder="Por ejemplo: viaje familiar"
              rows="2"
            />

            <div
              :if={@preview}
              id="request-preview"
              class="mb-4 rounded-lg bg-accent/5 p-3 text-sm ring-1 ring-accent/15"
            >
              <p class="font-medium">
                {days_label(@preview.working_days, "laborable")}
              </p>
              <p class="mt-0.5 text-base-content/70">
                {if @preview.remaining == 1, do: "Te quedará", else: "Te quedarán"} {days_label(
                  @preview.remaining
                )} de {String.downcase(type_label(@preview.type))} en {@preview.year}.
              </p>
            </div>

            <.button class="btn btn-primary w-full" phx-disable-with="Enviando...">
              Enviar solicitud
            </.button>
          </.form>
        </section>

        <section class="overflow-hidden rounded-box border border-base-300 bg-base-100 shadow-sm lg:col-span-3">
          <div class="flex items-center justify-between border-b border-base-300 px-6 py-4">
            <h2 class="text-base font-semibold">Mis solicitudes</h2>
            <span class="text-sm text-base-content/65">{@requests_count}</span>
          </div>

          <%!-- -mb-px hides the last divider under the card's own border. --%>
          <ul id="requests" phx-update="stream" class="-mb-px divide-y divide-base-300">
            <li id="requests-empty" class="hidden only:block">
              <.empty_state icon="hero-sun" title="Aún no has pedido ninguna ausencia">
                {if can_request?(@current_scope.user),
                  do: "Usa el formulario para solicitar tus vacaciones.",
                  else: "Las de tu equipo están en Aprobaciones."}
              </.empty_state>
            </li>
            <li
              :for={{dom_id, request} <- @streams.requests}
              id={dom_id}
              class="flex gap-4 px-6 py-4 transition hover:bg-base-200/50"
            >
              <div class="min-w-0 flex-1">
                <div class="flex flex-wrap items-center gap-x-3 gap-y-1">
                  <p class="font-medium">{format_range(request.start_date, request.end_date)}</p>
                  <.status_badge status={request.status} id={"#{dom_id}-status"} />
                </div>
                <div class="mt-1 flex flex-wrap items-center gap-x-3 text-sm text-base-content/70">
                  <.type_badge type={request.type} />
                  <span>{days_label(request.working_days, "laborable")}</span>
                </div>
                <p :if={request.employee_comment} class="mt-2 text-sm text-base-content/70">
                  “{request.employee_comment}”
                </p>
                <p
                  :if={request.manager_comment}
                  class="mt-2 rounded-lg bg-base-200 px-3 py-2 text-sm"
                >
                  <span class="font-medium">{reviewer_name(request)}:</span> {request.manager_comment}
                </p>
              </div>
              <div :if={request.status == :pending} class="shrink-0">
                <button
                  type="button"
                  id={"#{dom_id}-cancel"}
                  phx-click="cancel"
                  phx-value-id={request.id}
                  data-confirm="¿Cancelar esta solicitud?"
                  class="btn btn-ghost btn-sm text-base-content/70"
                >
                  Cancelar
                </button>
              </div>
            </li>
          </ul>
        </section>
      </div>
    </Layouts.app>
    """
  end

  attr :request, Request, default: nil
  attr :today, Date, required: true

  defp next_absence_card(assigns) do
    ~H"""
    <div
      id="next-absence"
      class="flex flex-col justify-center rounded-box border border-accent/20 bg-accent/5 p-5 shadow-sm sm:max-lg:col-span-2"
    >
      <div class="flex items-center justify-between gap-3">
        <h2 class="text-sm font-medium text-accent">Próxima ausencia</h2>
        <.status_badge :if={@request} status={@request.status} />
      </div>
      <%= if @request do %>
        <p class="mt-2 text-xl font-semibold tracking-tight">
          {starts_in(@request.start_date, @today)}
        </p>
        <p class="mt-1 text-sm">{format_range(@request.start_date, @request.end_date)}</p>
        <div class="mt-2 flex flex-wrap items-center gap-x-3 text-sm text-base-content/70">
          <.type_badge type={@request.type} />
          <span>{days_label(@request.working_days)}</span>
        </div>
      <% else %>
        <p class="mt-2 text-sm text-base-content/70">No tienes ninguna ausencia a la vista.</p>
      <% end %>
    </div>
    """
  end

  defp starts_in(start_date, today) do
    case Date.diff(start_date, today) do
      0 -> "Empieza hoy"
      1 -> "Empieza mañana"
      days when days > 1 -> "Faltan #{days} días"
      _ -> "Ya ha empezado"
    end
  end

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope
    if connected?(socket), do: TimeOff.subscribe_own_requests(scope)

    today = LocalDate.today()
    # Absences can only be requested for years whose holidays are configured.
    known_years = WorkingDays.years()

    {:ok,
     socket
     |> assign(:page_title, "Mis ausencias")
     |> assign(:today, today)
     |> assign(:last_day, "#{List.last(known_years)}-12-31")
     |> assign(:years, [today.year | Enum.filter(known_years, &(&1 == today.year + 1))])
     |> assign(:approver, approver(scope.user))
     |> assign(:type_options, AbsenceType.options())
     |> assign_new_form()
     |> load_requests()}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    year = parse_year(params["anio"], socket.assigns.years)
    {:noreply, socket |> assign(:year, year) |> load_balances()}
  end

  @impl true
  def handle_event("validate", %{"request" => params}, socket) do
    changeset = TimeOff.change_request(socket.assigns.current_scope, params)
    {:noreply, assign_form(socket, changeset, action: :validate)}
  end

  def handle_event("save", %{"request" => params}, socket) do
    case TimeOff.create_request(socket.assigns.current_scope, params) do
      {:ok, request} ->
        {:noreply,
         socket
         |> put_toast(
           :info,
           "Solicitud enviada: #{format_range(request.start_date, request.end_date)}."
         )
         |> assign_new_form()
         |> load_requests()
         |> assign(:year, request.start_date.year)
         |> load_balances()}

      {:error, changeset} ->
        {:noreply, socket |> clear_flash() |> assign_form(changeset, action: :insert)}
    end
  end

  def handle_event("cancel", %{"id" => id}, socket) do
    case TimeOff.cancel_request(socket.assigns.current_scope, id) do
      {:ok, _request} ->
        {:noreply,
         socket
         |> put_toast(:info, "Solicitud cancelada.")
         |> reload()}

      {:error, _changeset} ->
        {:noreply,
         socket
         |> put_toast(:error, "Esta solicitud ya no se puede cancelar.")
         |> reload()}
    end
  end

  # Broadcast by TimeOff when one of the user's requests changes,
  # e.g. the manager approves it in another browser.
  @impl true
  def handle_info({:time_off, event, request}, socket) do
    socket =
      case event do
        :approved -> put_toast(socket, :info, review_message(request, "ha aprobado"))
        :rejected -> put_toast(socket, :error, review_message(request, "ha rechazado"))
        :reopened -> put_toast(socket, :info, reopened_message(request))
        _ -> socket
      end

    {:noreply, reload(socket)}
  end

  ## Helpers

  # A manager without a manager has nobody to approve their requests.
  defp can_request?(%User{manager_id: nil} = user), do: not User.manager?(user)
  defp can_request?(%User{}), do: true

  defp reload(socket) do
    socket |> load_requests() |> load_balances() |> recheck_form()
  end

  # The form's errors and preview depend on the other requests: check what is
  # already written in it again, showing errors only if it showed them before.
  defp recheck_form(socket) do
    %{params: params, action: action} = socket.assigns.form
    changeset = TimeOff.change_request(socket.assigns.current_scope, params)
    assign_form(socket, changeset, action: action)
  end

  defp load_requests(socket) do
    requests = TimeOff.list_own_requests(socket.assigns.current_scope)

    socket
    |> assign(:next_absence, next_absence(requests, socket.assigns.today))
    |> assign(:requests_count, length(requests))
    |> stream(:requests, requests, reset: true)
  end

  # The first request, pending or approved, that isn't over yet.
  defp next_absence(requests, today) do
    requests
    |> Enum.filter(
      &(&1.status in Request.active_statuses() and not Date.before?(&1.end_date, today))
    )
    |> Enum.min_by(& &1.start_date, Date, fn -> nil end)
  end

  defp load_balances(socket) do
    assign(
      socket,
      :balances,
      TimeOff.list_balances(socket.assigns.current_scope, socket.assigns.year)
    )
  end

  defp assign_new_form(socket) do
    first_type = socket.assigns.type_options |> hd() |> elem(1)
    changeset = TimeOff.change_request(socket.assigns.current_scope, %{"type" => first_type})
    assign_form(socket, changeset)
  end

  defp assign_form(socket, changeset, opts \\ []) do
    socket
    |> assign(:form, to_form(changeset, opts))
    |> assign(:preview, preview(socket.assigns.current_scope, changeset))
  end

  # The "5 días laborables, te quedarán 18" box under the form.
  defp preview(scope, %Ecto.Changeset{valid?: true} = changeset) do
    with days when is_integer(days) <- Ecto.Changeset.get_field(changeset, :working_days),
         %Date{year: year} <- Ecto.Changeset.get_field(changeset, :start_date) do
      type = Ecto.Changeset.get_field(changeset, :type)
      balance = scope |> TimeOff.list_balances(year) |> Enum.find(&(&1.type == type))
      %{working_days: days, type: type, year: year, remaining: balance.available - days}
    else
      _ -> nil
    end
  end

  defp preview(_scope, _changeset), do: nil

  defp approver(%User{manager_id: nil}), do: nil
  defp approver(%User{manager_id: id}), do: Accounts.get_user!(id)

  defp reviewer_name(%{reviewed_by: %User{} = reviewer}), do: User.display_name(reviewer)
  defp reviewer_name(_request), do: "Responsable"

  defp review_message(request, verb) do
    "#{reviewer_name(request)} #{verb} tu solicitud del #{format_range(request.start_date, request.end_date)}."
  end

  defp reopened_message(request) do
    "Tu solicitud del #{format_range(request.start_date, request.end_date)} " <>
      "vuelve a estar pendiente: se ha deshecho la decisión."
  end

  defp parse_year(value, allowed) do
    Enum.find(allowed, hd(allowed), &(to_string(&1) == value))
  end
end
