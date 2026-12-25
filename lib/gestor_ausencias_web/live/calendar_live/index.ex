defmodule GestorAusenciasWeb.CalendarLive.Index do
  @moduledoc """
  "Team calendar": a month grid with one row per team member and
  one column per day. Approved absences are solid bars, pending ones striped.
  Under it, who is away today and in the next two weeks.

  Filters and the month live in the URL (`?mes=2027-02&empleado=3&tipo=vacaciones`,
  read by `GestorAusenciasWeb.CalendarParams`), so a filtered view can be
  bookmarked, shared or exported to CSV as it is. Every open calendar reloads
  when a request in the team changes (Phoenix.PubSub).
  """
  use GestorAusenciasWeb, :live_view

  alias GestorAusencias.{Accounts, LocalDate, TimeOff}
  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.{AbsenceType, Request, WorkingDays}
  alias GestorAusenciasWeb.CalendarParams

  # How far ahead "Next two weeks" looks.
  @upcoming_days 14

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:calendar} width={:wide}>
      <div class="flex flex-wrap items-end justify-between gap-4">
        <div>
          <h1 class="text-2xl font-semibold tracking-tight">{gettext("Team calendar")}</h1>
          <p class="mt-1 flex items-center gap-2 text-sm text-base-content/65">
            <span class="relative flex size-2">
              <span class="absolute inline-flex size-full animate-ping rounded-full bg-emerald-400 opacity-75"></span>
              <span class="relative inline-flex size-2 rounded-full bg-emerald-500"></span>
            </span>
            {gettext("Live: updates when time off is requested or approved.")}
          </p>
        </div>

        <.form
          for={@filter_form}
          id="calendar-filters"
          phx-change="filter"
          class="grid w-full grid-cols-2 items-end gap-3 sm:flex sm:w-auto"
        >
          <div class="min-w-0 sm:w-48">
            <.input
              field={@filter_form[:empleado]}
              type="select"
              label={gettext("Person")}
              options={[
                {gettext("Whole team"), ""} | Enum.map(@team, &{User.display_name(&1), &1.id})
              ]}
            />
          </div>
          <div class="min-w-0 sm:w-44">
            <.input
              field={@filter_form[:tipo]}
              type="select"
              label={gettext("Type")}
              options={[{gettext("All types"), ""} | @type_options]}
            />
          </div>
        </.form>
      </div>

      <div class="mt-6 flex items-center justify-between gap-3">
        <h2 id="calendar-month" class="text-lg font-semibold capitalize">
          {month_name(@month.month)} {@month.year}
        </h2>
        <div class="flex items-center gap-2">
          <.link
            id="export-csv"
            href={~p"/cuadrante/exportar?#{CalendarParams.query(@month, @filters)}"}
            class="btn btn-sm"
            title={gettext("Download this month's time off as CSV (Excel)")}
          >
            <.icon name="hero-arrow-down-tray" class="size-4" />
            <span class="hidden sm:inline">{gettext("Export")}</span>
            <span class="sr-only sm:hidden">{gettext("Export")}</span>
          </.link>
          <div class="flex items-center gap-1">
            <.link
              id="prev-month"
              patch={calendar_path(@month |> Date.shift(month: -1), @filters)}
              class="btn btn-ghost btn-sm btn-square"
              title={gettext("Previous month")}
            >
              <.icon name="hero-chevron-left" class="size-5" />
              <span class="sr-only">{gettext("Previous month")}</span>
            </.link>
            <.link
              id="this-month"
              patch={calendar_path(Date.beginning_of_month(@today), @filters)}
              class="btn btn-ghost btn-sm"
            >
              {gettext("Today")}
            </.link>
            <.link
              id="next-month"
              patch={calendar_path(@month |> Date.shift(month: 1), @filters)}
              class="btn btn-ghost btn-sm btn-square"
              title={gettext("Next month")}
            >
              <.icon name="hero-chevron-right" class="size-5" />
              <span class="sr-only">{gettext("Next month")}</span>
            </.link>
          </div>
        </div>
      </div>

      <div
        id="calendar-scroll"
        phx-hook=".ScrollToToday"
        data-month={Date.to_iso8601(@month)}
        class="mt-3 overflow-x-auto rounded-box border border-base-300 bg-base-100 shadow-sm"
      >
        <table id="team-calendar" class="w-full border-separate border-spacing-0 text-xs">
          <thead>
            <tr>
              <th
                scope="col"
                class="sticky left-0 z-10 border-b border-base-300 bg-base-100 px-3 py-2 text-left text-sm font-medium sm:min-w-40 sm:px-4"
              >
                <span class="sr-only sm:not-sr-only">{gettext("Person")}</span>
              </th>
              <th
                :for={day <- @days}
                scope="col"
                title={@holidays[day]}
                data-today={day == @today}
                class={[
                  "min-w-6 border-b border-base-300 px-0 py-2 text-center font-normal",
                  !WorkingDays.working_day?(day, @holidays) && "bg-base-200 text-base-content/65",
                  day == @today && "text-accent"
                ]}
              >
                <span class="block text-[10px] uppercase">{weekday_letter(day)}</span>
                <span class={[
                  "mx-auto mt-0.5 grid size-6 place-items-center rounded-full font-medium",
                  day == @today && "bg-accent text-accent-content"
                ]}>
                  {day.day}
                </span>
              </th>
              <th
                scope="col"
                class="border-b border-base-300 px-3 py-2 text-right font-medium text-base-content/65"
                title={gettext("Working days off this month")}
              >
                {gettext("Days")}
              </th>
            </tr>
          </thead>
          <tbody>
            <tr :for={member <- @rows} id={"row-#{member.id}"} class="group">
              <th
                scope="row"
                title={User.display_name(member)}
                class="sticky left-0 z-10 border-b border-base-200 bg-base-100 px-3 py-1.5 text-left font-normal group-hover:bg-base-200/60 sm:px-4"
              >
                <span class="flex items-center gap-2.5">
                  <.avatar user={member} size={:sm} />
                  <%!-- On phones only the avatar shows, to leave room for the days. --%>
                  <span class="sr-only sm:not-sr-only sm:truncate sm:text-sm">
                    {User.display_name(member)}
                  </span>
                </span>
              </th>
              <td
                :for={day <- @days}
                class={[
                  "h-11 border-b border-base-200 p-0",
                  !WorkingDays.working_day?(day, @holidays) && "bg-base-200",
                  day == @today && "bg-accent/5",
                  @bars[{member.id, day}] && "relative"
                ]}
              >
                <div
                  :if={bar = @bars[{member.id, day}]}
                  class="absolute inset-y-2"
                  style={bar_style(bar)}
                >
                  <.absence_bar
                    absence={bar.absence}
                    first={bar.first}
                    last={bar.last}
                    holidays={@holidays}
                    id={"absence-#{bar.absence.id}"}
                    class="h-full"
                  />
                </div>
              </td>
              <td class="border-b border-base-200 px-3 text-right text-sm font-medium tabular-nums">
                {Map.get(@days_off, member.id, 0)}
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <div class="mt-4 flex flex-wrap items-center gap-x-6 gap-y-2 text-xs text-base-content/70">
        <span :for={{label, type} <- @type_options} class="flex items-center gap-1.5">
          <span class={["size-3 rounded-sm", type_color(type)]}></span> {label}
        </span>
        <span class="flex items-center gap-1.5">
          <span class="pending-stripes size-3 rounded-sm bg-slate-500"></span> {gettext(
            "Awaiting approval"
          )}
        </span>
        <span class="flex items-center gap-1.5">
          <span class="size-3 rounded-sm border border-base-300 bg-base-200"></span>
          {gettext("Weekend or public holiday")}
        </span>
      </div>

      <p :if={@month_holidays != []} id="month-holidays" class="mt-3 text-xs text-base-content/65">
        {gettext("Public holidays:")}
        <span :for={{date, name} <- @month_holidays} class="mr-3">
          {format_day(date)} · {name}
        </span>
      </p>

      <%!-- Few people are away on one day, so that card is the narrow one. --%>
      <div class="mt-8 grid items-start gap-4 lg:grid-cols-3">
        <.summary_card id="away-today" title={gettext("Away today")}>
          <:note :if={WorkingDays.working_day?(@today, @holidays)}>
            {gettext("%{away} of %{total} people",
              away: @away_today |> Enum.uniq_by(& &1.user_id) |> length(),
              total: length(@team)
            )}
          </:note>
          <p
            :if={!WorkingDays.working_day?(@today, @holidays)}
            class="mt-2 text-sm text-base-content/65"
          >
            {if @holidays[@today],
              do: gettext("Today isn't a working day: %{holiday}.", holiday: @holidays[@today]),
              else: gettext("Today isn't a working day.")}
          </p>
          <p
            :if={WorkingDays.working_day?(@today, @holidays) && @away_today == []}
            class="mt-2 text-sm text-base-content/65"
          >
            {gettext("Nobody is away today.")}
          </p>
          <ul
            :if={WorkingDays.working_day?(@today, @holidays) && @away_today != []}
            class="mt-1 divide-y divide-base-300"
          >
            <.summary_row
              :for={absence <- @away_today}
              id={"away-#{absence.id}"}
              absence={absence}
            >
              {if absence.end_date == @today,
                do: gettext("Today is their last day away"),
                else: gettext("Until %{date}", date: format_date(absence.end_date))}
            </.summary_row>
          </ul>
        </.summary_card>

        <.summary_card id="upcoming" title={gettext("Next two weeks")} class="lg:col-span-2">
          <p :if={@upcoming == []} class="mt-2 text-sm text-base-content/65">
            {gettext("No more time off planned.")}
          </p>
          <ul :if={@upcoming != []} class="mt-1 divide-y divide-base-300">
            <.summary_row
              :for={absence <- @upcoming}
              id={"upcoming-#{absence.id}"}
              absence={absence}
            >
              {format_range(absence.start_date, absence.end_date)} · {days_label(absence.working_days)}
            </.summary_row>
          </ul>
        </.summary_card>
      </div>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".ScrollToToday">
        // When the month shown changes, scroll the grid so today is in view,
        // with a few days before it. Live updates of the same month don't move it.
        export default {
          mounted() { this.scroll() },
          updated() { if (this.el.dataset.month !== this.month) this.scroll() },
          scroll() {
            this.month = this.el.dataset.month
            const today = this.el.querySelector("th[data-today]")
            const names = this.el.querySelector("thead th")
            this.el.scrollLeft = today
              ? Math.max(0, today.offsetLeft - names.offsetWidth - today.offsetWidth * 3)
              : 0
          }
        }
      </script>
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :class, :any, default: nil
  slot :note
  slot :inner_block, required: true

  defp summary_card(assigns) do
    ~H"""
    <section
      id={@id}
      aria-labelledby={"#{@id}-title"}
      class={["rounded-box border border-base-300 bg-base-100 p-5 shadow-sm", @class]}
    >
      <div class="flex items-baseline justify-between gap-3">
        <h2 id={"#{@id}-title"} class="text-base font-semibold">{@title}</h2>
        <p :if={@note != []} class="text-xs text-base-content/65">{render_slot(@note)}</p>
      </div>
      {render_slot(@inner_block)}
    </section>
    """
  end

  attr :absence, Request, required: true
  attr :id, :string, required: true
  slot :inner_block, required: true

  defp summary_row(assigns) do
    ~H"""
    <li id={@id} class="flex items-center gap-3 py-2.5 text-sm last:pb-0">
      <.avatar user={@absence.user} size={:sm} />
      <div class="min-w-0 flex-1">
        <p class="truncate font-medium">{User.display_name(@absence.user)}</p>
        <p class="text-xs text-base-content/65">{render_slot(@inner_block)}</p>
      </div>
      <.status_badge :if={@absence.status == :pending} status={:pending} />
      <span class="hidden sm:inline"><.type_badge type={@absence.type} /></span>
    </li>
    """
  end

  # How far to place a bar from its first day's left edge, and how wide it is. A
  # bar is one element over several columns, so its stripes and corners don't
  # break between days. Two bars side by side keep a small gap.
  defp bar_style(%{absence: absence, first: first, last: last}) do
    left = if Date.before?(absence.start_date, first), do: 0, else: 2
    right = if Date.after?(absence.end_date, last), do: 0, else: 2
    days = Date.diff(last, first) + 1

    "left: #{left}px; width: calc(#{days * 100}% - #{left + right}px)"
  end

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope
    if connected?(socket), do: TimeOff.subscribe_team(scope)

    {:ok,
     socket
     |> assign(:page_title, gettext("Team calendar"))
     |> assign(:today, LocalDate.today())
     |> assign(:team, Accounts.list_team(scope.user))
     |> assign(:holidays, WorkingDays.holidays())
     |> assign(:type_options, AbsenceType.options())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    month = CalendarParams.month(params, socket.assigns.today)
    filters = CalendarParams.filters(params, socket.assigns.team)

    {:noreply,
     socket
     |> assign(:month, month)
     |> assign(:filters, filters)
     |> assign(:filter_form, filter_form(filters))
     |> load_month()
     |> load_summary()}
  end

  @impl true
  def handle_event("filter", %{"filters" => params}, socket) do
    filters = CalendarParams.filters(params, socket.assigns.team)

    {:noreply, push_patch(socket, to: calendar_path(socket.assigns.month, filters))}
  end

  @impl true
  def handle_info({:time_off, _event, _request}, socket) do
    {:noreply, socket |> load_month() |> load_summary()}
  end

  ## Data

  defp load_month(socket) do
    %{month: month, filters: filters, team: team, holidays: holidays} = socket.assigns
    first = Date.beginning_of_month(month)
    last = Date.end_of_month(month)
    days = Date.range(first, last) |> Enum.to_list()

    absences = TimeOff.list_team_absences(socket.assigns.current_scope, first, last, filters)

    # The part of each absence that falls in this month, by person and first day.
    bars =
      Map.new(absences, fn absence ->
        first = Enum.max([absence.start_date, first], Date)
        last = Enum.min([absence.end_date, last], Date)
        {{absence.user_id, first}, %{absence: absence, first: first, last: last}}
      end)

    days_off =
      Enum.reduce(bars, %{}, fn {{user_id, _day}, bar}, days_off ->
        days = WorkingDays.count(bar.first, bar.last, holidays)
        Map.update(days_off, user_id, days, &(&1 + days))
      end)

    rows = if filters.user_id, do: Enum.filter(team, &(&1.id == filters.user_id)), else: team

    month_holidays =
      holidays
      |> Enum.filter(fn {date, _name} ->
        date.year == month.year and date.month == month.month
      end)
      |> Enum.sort_by(fn {date, _name} -> date end, Date)

    assign(socket,
      days: days,
      bars: bars,
      days_off: days_off,
      rows: rows,
      month_holidays: month_holidays
    )
  end

  # Who is away now and soon, whatever month and filters are on screen.
  defp load_summary(socket) do
    today = socket.assigns.today
    until = Date.add(today, @upcoming_days)

    {started, upcoming} =
      socket.assigns.current_scope
      |> TimeOff.list_team_absences(today, until)
      |> Enum.split_with(&(not Date.after?(&1.start_date, today)))

    # A pending request that has already started doesn't mean the person is away.
    away_today = Enum.filter(started, &(&1.status == :approved))

    assign(socket, away_today: away_today, upcoming: upcoming)
  end

  ## URL params

  defp calendar_path(month, filters) do
    ~p"/cuadrante?#{CalendarParams.query(month, filters)}"
  end

  defp filter_form(filters) do
    to_form(
      %{
        "empleado" => filters.user_id && to_string(filters.user_id),
        "tipo" => filters.type && to_string(filters.type)
      },
      as: :filters
    )
  end
end
