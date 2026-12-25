defmodule GestorAusenciasWeb.ApprovalLive.Index do
  @moduledoc """
  "Approvals": a manager's pending requests, with who else in the team
  is off on the same days, and their latest decisions, which can be undone.
  Managers only.
  """
  use GestorAusenciasWeb, :live_view

  on_mount {GestorAusenciasWeb.UserAuth, :require_manager}

  alias GestorAusencias.{LocalDate, TimeOff}
  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.{Request, WorkingDays}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:approvals}>
      <div>
        <h1 class="text-2xl font-semibold tracking-tight">{gettext("Approvals")}</h1>
        <p class="mt-1 text-sm text-base-content/65">
          {gettext(
            "Your team's requests waiting for review. The list updates by itself when someone requests time off."
          )}
        </p>
      </div>

      <section class="mt-6" aria-labelledby="pending-title">
        <h2 id="pending-title" class="sr-only">{gettext("Pending requests")}</h2>
        <p class="mb-3 text-sm font-medium text-base-content/70">
          <span id="pending-count">{@pending_count}</span>
          {ngettext("pending request", "pending requests", @pending_count)}
        </p>

        <ul id="pending" phx-update="stream" class="space-y-4">
          <li
            id="pending-empty"
            class="hidden only:block rounded-box border border-base-300 bg-base-100 shadow-sm"
          >
            <.empty_state icon="hero-check-circle" title={gettext("All caught up")}>
              {gettext("Your team has no pending requests.")}
            </.empty_state>
          </li>
          <li
            :for={{dom_id, item} <- @streams.pending}
            id={dom_id}
            class="rounded-box border border-base-300 bg-base-100 p-5 shadow-sm"
          >
            <div class="flex flex-wrap items-start justify-between gap-x-4 gap-y-3">
              <div class="flex items-center gap-3">
                <.avatar user={item.request.user} />
                <div>
                  <p class="font-medium">{User.display_name(item.request.user)}</p>
                  <p class="text-sm text-base-content/65">
                    {gettext("Requested on %{date}", date: format_datetime(item.request.inserted_at))}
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

            <div
              :if={item.overlaps != []}
              id={"#{dom_id}-overlaps"}
              class="mt-4 flex flex-col gap-x-6 gap-y-3 sm:flex-row sm:items-center"
            >
              <.team_strip request={item.request} overlaps={item.overlaps} holidays={@holidays} />
              <div class="flex gap-2 text-sm text-amber-900 dark:text-amber-200">
                <.icon name="hero-exclamation-triangle" class="mt-0.5 size-4 shrink-0" />
                <div>
                  <p class="font-medium">{gettext("Also away on those days:")}</p>
                  <ul class="mt-1 space-y-0.5">
                    <li :for={other <- item.overlaps}>
                      {User.display_name(other.user)} · {format_range(
                        other.start_date,
                        other.end_date
                      )} ({String.downcase(status_label(other.status))})
                    </li>
                  </ul>
                </div>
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
              <%!-- Most requests are approved without a comment, so the field only
                   shows when it is asked for, or needed to reject. --%>
              <div
                :if={item.commenting?}
                id={"#{dom_id}-comment-box"}
                phx-mounted={JS.focus(to: "##{dom_id}-comment")}
              >
                <.input
                  field={item.form[:manager_comment]}
                  id={"#{dom_id}-comment"}
                  type="textarea"
                  phx-debounce="300"
                  rows="2"
                  label={gettext("Comment for the employee")}
                  placeholder={gettext("Required to reject the request")}
                />
              </div>
              <div class="flex flex-wrap items-center justify-between gap-3">
                <p id={"#{dom_id}-balance"} class="text-sm text-base-content/70">
                  <.rich_text text={
                    ngettext(
                      "This would leave *1 day* of %{type} in %{year}",
                      "This would leave *%{count} days* of %{type} in %{year}",
                      item.balance.available,
                      type: type_in_sentence(item.request.type),
                      year: item.balance.year
                    )
                  } />
                </p>
                <div class="flex w-full gap-2 sm:ml-auto sm:w-auto">
                  <button
                    :if={!item.commenting?}
                    type="button"
                    id={"#{dom_id}-add-comment"}
                    phx-click="comment"
                    phx-value-id={item.request.id}
                    class="btn btn-ghost text-base-content/70"
                    title={gettext("Add a comment for the employee")}
                  >
                    <.icon name="hero-chat-bubble-left-ellipsis" class="size-4" />
                    <span class="sr-only sm:not-sr-only">{gettext("Comment")}</span>
                  </button>
                  <button
                    type="submit"
                    name="decision"
                    value="rejected"
                    id={"#{dom_id}-reject"}
                    class="btn flex-1 border-current bg-transparent text-rose-700 shadow-none hover:bg-rose-50 sm:flex-none dark:text-rose-400 dark:hover:bg-rose-400/10"
                    phx-disable-with={gettext("Rejecting...")}
                  >
                    <.icon name="hero-x-mark" class="size-4 max-[23rem]:hidden" /> {gettext("Reject")}
                  </button>
                  <button
                    type="submit"
                    name="decision"
                    value="approved"
                    id={"#{dom_id}-approve"}
                    class="btn btn-primary flex-1 sm:flex-none"
                    phx-disable-with={gettext("Approving...")}
                  >
                    <.icon name="hero-check" class="size-4 max-[23rem]:hidden" /> {gettext("Approve")}
                  </button>
                </div>
              </div>
            </.form>
          </li>
        </ul>
      </section>

      <section class="mt-10" aria-labelledby="recent-title">
        <h2 id="recent-title" class="text-base font-semibold">{gettext("Latest decisions")}</h2>
        <div class="mt-3 overflow-hidden rounded-box border border-base-300 bg-base-100 shadow-sm">
          <ul id="recent" phx-update="stream" class="-mb-px divide-y divide-base-300">
            <li
              id="recent-empty"
              class="hidden only:block px-6 py-8 text-center text-sm text-base-content/65"
            >
              {gettext("You haven't reviewed any requests yet.")}
            </li>
            <li
              :for={{dom_id, request} <- @streams.recent}
              id={dom_id}
              class="flex flex-wrap items-center gap-x-4 gap-y-1 px-5 py-3 text-sm"
            >
              <.avatar user={request.user} size={:sm} />
              <span class="min-w-0 flex-1 font-medium sm:w-36 sm:flex-none">
                {User.display_name(request.user)}
              </span>
              <%!-- Next to the name on phones, at the end of the line from sm up. --%>
              <button
                :if={Request.reopenable?(request, @today)}
                type="button"
                id={"#{dom_id}-undo"}
                phx-click="reopen"
                phx-value-id={request.id}
                phx-disable-with={gettext("Undoing...")}
                class="btn btn-ghost btn-sm text-base-content/70 sm:order-1 sm:ml-auto"
                title={gettext("The request goes back to pending")}
              >
                <.icon name="hero-arrow-uturn-left" class="size-4" /> {gettext("Undo")}
                <span class="sr-only">
                  {gettext("the decision on %{name}, %{dates}",
                    name: User.display_name(request.user),
                    dates: format_range(request.start_date, request.end_date)
                  )}
                </span>
              </button>
              <span class="basis-full sm:w-40 sm:basis-auto">
                {format_range(request.start_date, request.end_date)}
              </span>
              <span class="w-32"><.type_badge type={request.type} /></span>
              <.status_badge status={request.status} />
              <p
                :if={request.manager_comment}
                class="basis-full wrap-anywhere text-base-content/65 sm:order-2 sm:pl-11"
              >
                “{request.manager_comment}”
              </p>
            </li>
          </ul>
        </div>
      </section>
    </Layouts.app>
    """
  end

  attr :request, Request, required: true
  attr :overlaps, :list, required: true
  attr :holidays, :map, required: true

  # The weeks of the request in small: the requester's bar, and one line for each
  # person who is away on some of the same days. The text next to it says the same.
  defp team_strip(assigns) do
    %{request: request, overlaps: overlaps} = assigns

    rows =
      [request | overlaps]
      |> Enum.group_by(& &1.user_id)
      |> Map.values()
      |> Enum.sort_by(&(hd(&1).user_id != request.user_id))

    assigns = assign(assigns, :rows, rows)

    ~H"""
    <div class="max-w-full shrink-0 overflow-x-auto max-sm:pb-2" aria-hidden="true">
      <.mini_calendar
        first={Date.beginning_of_week(@request.start_date)}
        last={Date.end_of_week(@request.end_date)}
        rows={@rows}
        holidays={@holidays}
        class="w-max"
      />
    </div>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: TimeOff.subscribe_team(socket.assigns.current_scope)

    {:ok,
     socket
     |> assign(:page_title, gettext("Approvals"))
     |> assign(:holidays, WorkingDays.holidays())
     |> assign(:drafts, %{})
     |> load()}
  end

  @impl true
  def handle_event("draft", params, socket) do
    {:noreply, save_draft(socket, params)}
  end

  def handle_event("comment", %{"id" => id}, socket) do
    {:noreply, socket |> open_comment(id) |> load()}
  end

  # Rejecting needs a reason: the first click opens the field to write it.
  def handle_event("review", %{"request_id" => id, "decision" => "rejected"} = params, socket)
      when not is_map_key(params, "manager_comment") do
    {:noreply, socket |> open_comment(id) |> load()}
  end

  def handle_event("review", %{"request_id" => id, "decision" => decision} = params, socket)
      when decision in ["approved", "rejected"] do
    decision = String.to_existing_atom(decision)
    attrs = %{"manager_comment" => params["manager_comment"]}
    socket = save_draft(socket, params)

    case TimeOff.review_request(socket.assigns.current_scope, id, decision, attrs) do
      {:ok, request} ->
        {:noreply, socket |> put_toast(:info, reviewed_message(request)) |> load()}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, socket |> put_toast(:error, error_message(changeset)) |> load()}
    end
  end

  def handle_event("review", _params, socket) do
    {:noreply, put_toast(socket, :error, gettext("Choose approve or reject."))}
  end

  # The list may be old: another tab may have undone it, or the employee may have
  # asked for those days again. The error says which.
  def handle_event("reopen", %{"id" => id}, socket) do
    socket =
      case TimeOff.reopen_request(socket.assigns.current_scope, id) do
        {:ok, request} ->
          name = User.display_name(request.user)
          put_toast(socket, :info, gettext("%{name}'s request is pending again.", name: name))

        {:error, %Ecto.Changeset{} = changeset} ->
          put_toast(
            socket,
            :error,
            gettext("This can't be undone: %{reason}.", reason: error_text(changeset))
          )
      end

    {:noreply, load(socket)}
  end

  # Someone in the team created or cancelled a request, or a decision was made or undone.
  @impl true
  def handle_info({:time_off, _event, _request}, socket) do
    {:noreply, load(socket)}
  end

  # Comments being written, by request id: a card shows its comment field when it
  # has an entry here. `load/1` draws every card again when anything changes in
  # the team, and without this it would empty them.
  defp open_comment(socket, id) do
    update(socket, :drafts, &Map.put_new(&1, id, ""))
  end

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
          commenting?: is_map_key(drafts, to_string(request.id)),
          overlaps: Map.fetch!(overlaps, request.id),
          balance: TimeOff.balance_for_review(scope, request)
        }
      end)

    socket
    |> assign(:drafts, drafts)
    |> assign(:today, LocalDate.today())
    |> assign(:pending_count, length(items))
    |> stream(:pending, items, reset: true)
    |> stream(:recent, TimeOff.list_recent_reviews(scope), reset: true)
  end

  defp reviewed_message(%{status: :approved, user: user}),
    do: gettext("%{name}'s request was approved.", name: User.display_name(user))

  defp reviewed_message(%{status: :rejected, user: user}),
    do: gettext("%{name}'s request was rejected.", name: User.display_name(user))

  # "Give a reason for the rejection." / "This request is no longer pending."
  defp error_message(changeset) do
    {first, rest} = changeset |> error_text() |> String.split_at(1)
    String.upcase(first) <> rest <> "."
  end

  defp error_text(%Ecto.Changeset{errors: errors}) do
    Enum.map_join(errors, "; ", fn {_field, error} -> translate_error(error) end)
  end
end
