defmodule GestorAusenciasWeb.CalendarLive.Index do
  @moduledoc """
  "Cuadrante del equipo": a month grid with one row per team member and
  one column per day. Approved absences are solid, pending ones striped.

  Filters and the month live in the URL (`?mes=2027-02&empleado=3&tipo=vacaciones`),
  so a filtered view can be bookmarked or shared. Every open calendar
  reloads when a request in the team changes (Phoenix.PubSub).
  """
  use GestorAusenciasWeb, :live_view

  alias GestorAusencias.{Accounts, TimeOff}
  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.{AbsenceType, WorkingDays}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:calendar} width={:wide}>
      <div class="flex flex-wrap items-end justify-between gap-4">
        <div>
          <h1 class="text-2xl font-semibold tracking-tight">Cuadrante del equipo</h1>
          <p class="mt-1 flex items-center gap-2 text-sm text-base-content/60">
            <span class="relative flex size-2">
              <span class="absolute inline-flex size-full animate-ping rounded-full bg-emerald-400 opacity-75"></span>
              <span class="relative inline-flex size-2 rounded-full bg-emerald-500"></span>
            </span>
            En directo: se actualiza cuando se pide o aprueba una ausencia.
          </p>
        </div>

        <.form
          for={@filter_form}
          id="calendar-filters"
          phx-change="filter"
          class="flex flex-wrap items-end gap-3"
        >
          <div class="w-48">
            <.input
              field={@filter_form[:empleado]}
              type="select"
              label="Persona"
              options={[{"Todo el equipo", ""} | Enum.map(@team, &{User.display_name(&1), &1.id})]}
            />
          </div>
          <div class="w-44">
            <.input
              field={@filter_form[:tipo]}
              type="select"
              label="Tipo"
              options={[{"Todos los tipos", ""} | @type_options]}
            />
          </div>
        </.form>
      </div>

      <div class="mt-6 flex items-center justify-between gap-3">
        <h2 id="calendar-month" class="text-lg font-semibold capitalize">
          {month_name(@month.month)} {@month.year}
        </h2>
        <div class="flex items-center gap-1">
          <.link
            id="prev-month"
            patch={calendar_path(@month |> Date.shift(month: -1), @filters)}
            class="btn btn-ghost btn-sm btn-square"
            title="Mes anterior"
          >
            <.icon name="hero-chevron-left" class="size-5" />
            <span class="sr-only">Mes anterior</span>
          </.link>
          <.link
            id="this-month"
            patch={calendar_path(Date.beginning_of_month(@today), @filters)}
            class="btn btn-ghost btn-sm"
          >
            Hoy
          </.link>
          <.link
            id="next-month"
            patch={calendar_path(@month |> Date.shift(month: 1), @filters)}
            class="btn btn-ghost btn-sm btn-square"
            title="Mes siguiente"
          >
            <.icon name="hero-chevron-right" class="size-5" />
            <span class="sr-only">Mes siguiente</span>
          </.link>
        </div>
      </div>

      <div class="mt-3 overflow-x-auto rounded-box border border-base-300 bg-base-100 shadow-sm">
        <table id="team-calendar" class="w-full border-separate border-spacing-0 text-xs">
          <thead>
            <tr>
              <th
                scope="col"
                class="sticky left-0 z-10 min-w-44 border-b border-base-300 bg-base-100 px-4 py-2 text-left text-sm font-medium"
              >
                Persona
              </th>
              <th
                :for={day <- @days}
                scope="col"
                title={@holidays[day]}
                class={[
                  "min-w-7 border-b border-base-300 px-0 py-2 text-center font-normal",
                  !WorkingDays.working_day?(day, @holidays) && "bg-base-200 text-base-content/40",
                  day == @today && "text-primary"
                ]}
              >
                <span class="block text-[10px] uppercase">{weekday_letter(day)}</span>
                <span class={[
                  "mx-auto mt-0.5 grid size-6 place-items-center rounded-full font-medium",
                  day == @today && "bg-primary text-primary-content"
                ]}>
                  {day.day}
                </span>
              </th>
              <th
                scope="col"
                class="border-b border-base-300 px-3 py-2 text-right font-medium text-base-content/60"
                title="Días laborables de ausencia este mes"
              >
                Días
              </th>
            </tr>
          </thead>
          <tbody>
            <tr :for={member <- @rows} id={"row-#{member.id}"} class="group">
              <th
                scope="row"
                class="sticky left-0 z-10 border-b border-base-200 bg-base-100 px-4 py-1.5 text-left font-normal group-hover:bg-base-200/60"
              >
                <span class="flex items-center gap-2.5">
                  <.avatar user={member} size={:sm} />
                  <span class="truncate text-sm">{User.display_name(member)}</span>
                </span>
              </th>
              <td
                :for={day <- @days}
                class={[
                  "border-b border-base-200 px-px py-1.5",
                  !WorkingDays.working_day?(day, @holidays) && "bg-base-200",
                  day == @today && "bg-primary/5"
                ]}
              >
                <.cell
                  absence={@cells[{member.id, day}]}
                  id={"cell-#{member.id}-#{Date.to_iso8601(day)}"}
                  working_day={WorkingDays.working_day?(day, @holidays)}
                />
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
          <span class="pending-stripes size-3 rounded-sm bg-slate-400"></span> Pendiente de aprobar
        </span>
        <span class="flex items-center gap-1.5">
          <span class="size-3 rounded-sm border border-base-300 bg-base-200"></span>
          Fin de semana o festivo
        </span>
      </div>

      <p :if={@month_holidays != []} id="month-holidays" class="mt-3 text-xs text-base-content/60">
        Festivos:
        <span :for={{date, name} <- @month_holidays} class="mr-3">
          {date.day} {String.slice(month_name(date.month), 0, 3)} · {name}
        </span>
      </p>
    </Layouts.app>
    """
  end

  attr :absence, :any, required: true
  attr :id, :string, required: true
  attr :working_day, :boolean, required: true

  defp cell(%{absence: nil} = assigns) do
    ~H"""
    <div class="h-7"></div>
    """
  end

  defp cell(assigns) do
    ~H"""
    <div
      id={@id}
      data-status={@absence.status}
      title={"#{User.display_name(@absence.user)} · #{type_label(@absence.type)} · #{status_label(@absence.status)} · #{format_range(@absence.start_date, @absence.end_date)}"}
      class={[
        "h-7 rounded-sm transition",
        type_color(@absence.type),
        @absence.status == :pending && "pending-stripes opacity-70",
        !@working_day && "opacity-30"
      ]}
    >
    </div>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope
    if connected?(socket), do: TimeOff.subscribe_team(scope)

    {:ok,
     socket
     |> assign(:page_title, "Cuadrante del equipo")
     |> assign(:today, Date.utc_today())
     |> assign(:team, Accounts.list_team(scope.user))
     |> assign(:holidays, WorkingDays.holidays())
     |> assign(:type_options, AbsenceType.options())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    month = parse_month(params["mes"], socket.assigns.today)

    filters = %{
      user_id: parse_member(params["empleado"], socket.assigns.team),
      type: parse_type(params["tipo"])
    }

    {:noreply,
     socket
     |> assign(:month, month)
     |> assign(:filters, filters)
     |> assign(:filter_form, filter_form(filters))
     |> load_month()}
  end

  @impl true
  def handle_event("filter", %{"filters" => params}, socket) do
    filters = %{
      user_id: parse_member(params["empleado"], socket.assigns.team),
      type: parse_type(params["tipo"])
    }

    {:noreply, push_patch(socket, to: calendar_path(socket.assigns.month, filters))}
  end

  @impl true
  def handle_info({:time_off, _event, _request}, socket) do
    {:noreply, load_month(socket)}
  end

  ## Data

  defp load_month(socket) do
    %{month: month, filters: filters, team: team, holidays: holidays} = socket.assigns
    first = Date.beginning_of_month(month)
    last = Date.end_of_month(month)
    days = Date.range(first, last) |> Enum.to_list()

    absences = TimeOff.list_team_absences(socket.assigns.current_scope, first, last, filters)

    cells =
      for absence <- absences,
          day <-
            Date.range(
              Enum.max([absence.start_date, first], Date),
              Enum.min([absence.end_date, last], Date)
            ),
          into: %{},
          do: {{absence.user_id, day}, absence}

    days_off =
      cells
      |> Enum.filter(fn {{_user_id, day}, _absence} ->
        WorkingDays.working_day?(day, holidays)
      end)
      |> Enum.frequencies_by(fn {{user_id, _day}, _absence} -> user_id end)

    rows = if filters.user_id, do: Enum.filter(team, &(&1.id == filters.user_id)), else: team

    month_holidays =
      holidays
      |> Enum.filter(fn {date, _name} ->
        date.year == month.year and date.month == month.month
      end)
      |> Enum.sort_by(fn {date, _name} -> date end, Date)

    assign(socket,
      days: days,
      cells: cells,
      days_off: days_off,
      rows: rows,
      month_holidays: month_holidays
    )
  end

  ## URL params

  defp calendar_path(month, filters) do
    params =
      [
        mes: Calendar.strftime(month, "%Y-%m"),
        empleado: filters.user_id,
        tipo: filters.type
      ]
      |> Enum.reject(fn {_key, value} -> is_nil(value) end)

    ~p"/cuadrante?#{params}"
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

  defp parse_month(value, today) do
    with value when is_binary(value) <- value,
         [year, month] <- String.split(value, "-"),
         {year, ""} <- Integer.parse(year),
         {month, ""} <- Integer.parse(month),
         {:ok, date} <- Date.new(year, month, 1) do
      date
    else
      _ -> Date.beginning_of_month(today)
    end
  end

  # Only ids of people in the user's team are accepted.
  defp parse_member(value, team) do
    with value when is_binary(value) <- value,
         {id, ""} <- Integer.parse(value),
         true <- Enum.any?(team, &(&1.id == id)) do
      id
    else
      _ -> nil
    end
  end

  # Compare with the known types instead of String.to_atom/1 on user input.
  defp parse_type(value) do
    Enum.find(AbsenceType.keys(), &(to_string(&1) == value))
  end
end
