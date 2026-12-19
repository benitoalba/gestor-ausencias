defmodule GestorAusenciasWeb.ApprovalLive.Index do
  @moduledoc """
  "Aprobaciones": a manager's pending requests, with who else in the team
  is off on the same days, and their latest decisions. Managers only.
  """
  use GestorAusenciasWeb, :live_view

  on_mount {GestorAusenciasWeb.UserAuth, :require_manager}

  alias GestorAusencias.TimeOff
  alias GestorAusencias.Accounts.User

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:approvals}>
      <div>
        <h1 class="text-2xl font-semibold tracking-tight">Aprobaciones</h1>
        <p class="mt-1 text-sm text-base-content/65">
          Solicitudes de tu equipo pendientes de revisar.
          Se actualiza sola cuando alguien pide una ausencia.
        </p>
      </div>

      <section class="mt-6" aria-labelledby="pending-title">
        <h2 id="pending-title" class="sr-only">Pendientes</h2>
        <p class="mb-3 text-sm font-medium text-base-content/70">
          <span id="pending-count">{@pending_count}</span>
          {if @pending_count == 1, do: "solicitud pendiente", else: "solicitudes pendientes"}
        </p>

        <ul id="pending" phx-update="stream" class="space-y-4">
          <li
            id="pending-empty"
            class="hidden only:block rounded-box border border-base-300 bg-base-100 shadow-sm"
          >
            <.empty_state icon="hero-check-circle" title="Todo al día">
              No hay solicitudes pendientes en tu equipo.
            </.empty_state>
          </li>
          <li
            :for={{dom_id, item} <- @streams.pending}
            id={dom_id}
            class="rounded-box border border-base-300 bg-base-100 p-5 shadow-sm"
          >
            <div class="flex flex-wrap items-start justify-between gap-4">
              <div class="flex items-center gap-3">
                <.avatar user={item.request.user} />
                <div>
                  <p class="font-medium">{User.display_name(item.request.user)}</p>
                  <p class="text-sm text-base-content/65">
                    Pedida el {format_datetime(item.request.inserted_at)}
                  </p>
                </div>
              </div>
              <div class="sm:text-right">
                <p class="font-medium">
                  {format_range(item.request.start_date, item.request.end_date)}
                </p>
                <div class="mt-1 flex items-center gap-3 text-sm text-base-content/70 sm:justify-end">
                  <.type_badge type={item.request.type} />
                  <span>{days_label(item.request.working_days)}</span>
                </div>
              </div>
            </div>

            <p :if={item.request.employee_comment} class="mt-3 text-sm text-base-content/70">
              “{item.request.employee_comment}”
            </p>

            <div class="mt-3 flex flex-wrap gap-2 text-sm">
              <span class="rounded-lg bg-base-200 px-2.5 py-1">
                Saldo de {String.downcase(type_label(item.request.type))} en {item.balance.year}:
                <span class="font-medium">{days_label(item.balance.available)}</span>
                tras esta solicitud
              </span>
            </div>

            <div
              :if={item.overlaps != []}
              id={"#{dom_id}-overlaps"}
              class="mt-3 flex gap-2.5 rounded-lg bg-amber-50 p-3 text-sm text-amber-900 ring-1 ring-amber-600/20 dark:bg-amber-400/10 dark:text-amber-200 dark:ring-amber-400/25"
            >
              <.icon name="hero-exclamation-triangle" class="mt-0.5 size-4 shrink-0" />
              <div>
                <p class="font-medium">También ausentes esos días:</p>
                <ul class="mt-1 space-y-0.5">
                  <li :for={other <- item.overlaps}>
                    {User.display_name(other.user)} · {format_range(other.start_date, other.end_date)} ({String.downcase(
                      status_label(other.status)
                    )})
                  </li>
                </ul>
              </div>
            </div>

            <.form
              for={item.form}
              id={"#{dom_id}-form"}
              phx-change="draft"
              phx-submit="review"
              class="mt-4 border-t border-base-300 pt-4"
            >
              <input type="hidden" name="request_id" value={item.request.id} />
              <.input
                field={item.form[:manager_comment]}
                id={"#{dom_id}-comment"}
                type="textarea"
                phx-debounce="300"
                rows="2"
                label="Comentario para el empleado"
                placeholder="Obligatorio si la rechazas"
              />
              <div class="flex justify-end gap-2">
                <button
                  type="submit"
                  name="decision"
                  value="rejected"
                  id={"#{dom_id}-reject"}
                  class="btn border-current bg-transparent text-rose-700 shadow-none hover:bg-rose-50 dark:text-rose-400 dark:hover:bg-rose-400/10"
                  phx-disable-with="Rechazando..."
                >
                  <.icon name="hero-x-mark" class="size-4" /> Rechazar
                </button>
                <button
                  type="submit"
                  name="decision"
                  value="approved"
                  id={"#{dom_id}-approve"}
                  class="btn btn-primary"
                  phx-disable-with="Aprobando..."
                >
                  <.icon name="hero-check" class="size-4" /> Aprobar
                </button>
              </div>
            </.form>
          </li>
        </ul>
      </section>

      <section class="mt-10" aria-labelledby="recent-title">
        <h2 id="recent-title" class="text-base font-semibold">Últimas decisiones</h2>
        <div class="mt-3 overflow-hidden rounded-box border border-base-300 bg-base-100 shadow-sm">
          <ul id="recent" phx-update="stream" class="divide-y divide-base-300">
            <li
              id="recent-empty"
              class="hidden only:block px-6 py-8 text-center text-sm text-base-content/65"
            >
              Todavía no has revisado ninguna solicitud.
            </li>
            <li
              :for={{dom_id, request} <- @streams.recent}
              id={dom_id}
              class="flex flex-wrap items-center gap-x-4 gap-y-1 px-5 py-3 text-sm"
            >
              <.avatar user={request.user} size={:sm} />
              <span class="w-36 font-medium">{User.display_name(request.user)}</span>
              <span class="w-40">{format_range(request.start_date, request.end_date)}</span>
              <span class="w-32"><.type_badge type={request.type} /></span>
              <.status_badge status={request.status} />
              <span
                :if={request.manager_comment}
                class="min-w-0 wrap-anywhere text-base-content/65"
              >
                “{request.manager_comment}”
              </span>
            </li>
          </ul>
        </div>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: TimeOff.subscribe_team(socket.assigns.current_scope)

    {:ok,
     socket
     |> assign(:page_title, "Aprobaciones")
     |> assign(:drafts, %{})
     |> load()}
  end

  @impl true
  def handle_event("draft", params, socket) do
    {:noreply, save_draft(socket, params)}
  end

  def handle_event("review", %{"request_id" => id, "decision" => decision} = params, socket)
      when decision in ["approved", "rejected"] do
    decision = String.to_existing_atom(decision)
    attrs = %{"manager_comment" => params["manager_comment"]}
    socket = save_draft(socket, params)

    case TimeOff.review_request(socket.assigns.current_scope, id, decision, attrs) do
      {:ok, request} ->
        verb = if decision == :approved, do: "aprobada", else: "rechazada"

        {:noreply,
         socket
         |> put_toast(:info, "Solicitud de #{User.display_name(request.user)} #{verb}.")
         |> load()}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, socket |> put_toast(:error, error_message(changeset)) |> load()}
    end
  end

  def handle_event("review", _params, socket) do
    {:noreply, put_toast(socket, :error, "Elige aprobar o rechazar.")}
  end

  # Someone in the team created, cancelled or got a decision on a request.
  @impl true
  def handle_info({:time_off, _event, _request}, socket) do
    {:noreply, load(socket)}
  end

  # Comments being written, by request id. `load/1` draws every card again when
  # anything changes in the team, and without this it would empty them.
  defp save_draft(socket, %{"request_id" => id, "manager_comment" => comment}) do
    update(socket, :drafts, &Map.put(&1, id, comment))
  end

  defp save_draft(socket, _params), do: socket

  defp load(socket) do
    scope = socket.assigns.current_scope
    pending = TimeOff.list_pending_reviews(scope)
    overlaps = TimeOff.team_overlaps(scope, pending)
    drafts = Map.take(socket.assigns.drafts, Enum.map(pending, &to_string(&1.id)))

    items =
      Enum.map(pending, fn request ->
        %{
          id: request.id,
          request: request,
          form: to_form(%{"manager_comment" => drafts[to_string(request.id)]}),
          overlaps: Map.fetch!(overlaps, request.id),
          balance: TimeOff.balance_for_review(scope, request)
        }
      end)

    socket
    |> assign(:drafts, drafts)
    |> assign(:pending_count, length(items))
    |> stream(:pending, items, reset: true)
    |> stream(:recent, TimeOff.list_recent_reviews(scope), reset: true)
  end

  # "Indica el motivo del rechazo." / "Esta solicitud ya no está pendiente."
  defp error_message(%Ecto.Changeset{errors: errors}) do
    message = Enum.map_join(errors, "; ", fn {_field, error} -> translate_error(error) end)
    {first, rest} = String.split_at(message, 1)
    String.upcase(first) <> rest <> "."
  end
end
