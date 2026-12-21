defmodule GestorAusenciasWeb.TimeOffComponents do
  @moduledoc """
  UI building blocks for the time-off screens: badges, avatars, balance
  cards and Spanish date formatting. Imported into every LiveView and
  template through `GestorAusenciasWeb.html_helpers/0`.

  Tailwind only generates classes it can find written out in full in the
  source, so every colour class below is a complete literal string.
  """
  use Phoenix.Component

  import GestorAusenciasWeb.CoreComponents, only: [icon: 1]

  alias GestorAusencias.Accounts.User
  alias GestorAusencias.LocalDate
  alias GestorAusencias.TimeOff.{AbsenceType, Balance}

  ## Dates

  @months ~w(enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre)
  @short_months ~w(ene feb mar abr may jun jul ago sep oct nov dic)
  @weekdays ~w(lunes martes miércoles jueves viernes sábado domingo)
  @weekday_letters ~w(L M X J V S D)

  @doc ~S|"1 feb 2027"|
  def format_date(%Date{} = date),
    do: "#{date.day} #{Enum.at(@short_months, date.month - 1)} #{date.year}"

  @doc ~S|"lunes, 1 de febrero"|
  def format_date_long(%Date{} = date) do
    weekday = Enum.at(@weekdays, Date.day_of_week(date) - 1)
    "#{weekday}, #{date.day} de #{month_name(date.month)}"
  end

  @doc ~S|"1–5 feb 2027", "28 ene – 3 feb 2027" or "1 feb 2027" for a single day|
  def format_range(%Date{} = first, %Date{} = last) do
    cond do
      first == last ->
        format_date(first)

      first.year == last.year and first.month == last.month ->
        "#{first.day}–#{format_date(last)}"

      first.year == last.year ->
        "#{first.day} #{Enum.at(@short_months, first.month - 1)} – #{format_date(last)}"

      true ->
        "#{format_date(first)} – #{format_date(last)}"
    end
  end

  def month_name(month) when month in 1..12, do: Enum.at(@months, month - 1)

  @doc "One-letter weekday used in the calendar header (L M X J V S D)."
  def weekday_letter(%Date{} = date), do: Enum.at(@weekday_letters, Date.day_of_week(date) - 1)

  @doc "The date in Spain of a moment stored in UTC."
  def format_datetime(%DateTime{} = datetime) do
    datetime |> LocalDate.from_utc() |> format_date()
  end

  @doc ~S|"1 día" / "5 días"|
  def days_label(1), do: "1 día"
  def days_label(days), do: "#{days} días"

  @doc ~S|With an adjective that agrees: "1 día laborable" / "5 días laborables"|
  def days_label(1, adjective), do: "1 día #{adjective}"
  def days_label(days, adjective), do: "#{days} días #{adjective}s"

  ## Labels

  def status_label(:pending), do: "Pendiente"
  def status_label(:approved), do: "Aprobada"
  def status_label(:rejected), do: "Rechazada"
  def status_label(:cancelled), do: "Cancelada"

  def type_label(type), do: AbsenceType.label(type)

  ## Colours

  # Cell colour of each absence type in the calendar and its legend. The light
  # theme uses a darker sky so the blocks stand out from white cells at 3:1.
  @type_colors %{
    vacaciones: "bg-sky-600 dark:bg-sky-500",
    asuntos_propios: "bg-violet-500"
  }

  @doc "Solid background class for an absence type."
  def type_color(type), do: Map.get(@type_colors, type, "bg-slate-500")

  ## Components

  @doc "Coloured pill with the request status."
  attr :status, :atom, required: true
  attr :id, :string, default: nil

  def status_badge(assigns) do
    ~H"""
    <span
      id={@id}
      class={[
        "inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-medium ring-1 ring-inset",
        status_classes(@status)
      ]}
    >
      <span class={["size-1.5 rounded-full", status_dot(@status)]} aria-hidden="true"></span>
      {status_label(@status)}
    </span>
    """
  end

  defp status_classes(:pending),
    do:
      "bg-amber-50 text-amber-800 ring-amber-600/20 dark:bg-amber-400/10 dark:text-amber-300 dark:ring-amber-400/25"

  defp status_classes(:approved),
    do:
      "bg-emerald-50 text-emerald-800 ring-emerald-600/20 dark:bg-emerald-400/10 dark:text-emerald-300 dark:ring-emerald-400/25"

  defp status_classes(:rejected),
    do:
      "bg-rose-50 text-rose-800 ring-rose-600/20 dark:bg-rose-400/10 dark:text-rose-300 dark:ring-rose-400/25"

  defp status_classes(:cancelled),
    do:
      "bg-slate-100 text-slate-600 ring-slate-500/20 dark:bg-slate-400/10 dark:text-slate-400 dark:ring-slate-400/20"

  defp status_dot(:pending), do: "bg-amber-500"
  defp status_dot(:approved), do: "bg-emerald-500"
  defp status_dot(:rejected), do: "bg-rose-500"
  defp status_dot(:cancelled), do: "bg-slate-400"

  @doc "Absence type with its colour dot."
  attr :type, :atom, required: true

  def type_badge(assigns) do
    ~H"""
    <span class="inline-flex items-center gap-2 text-sm font-medium">
      <span class={["size-2.5 rounded-sm", type_color(@type)]} aria-hidden="true"></span>
      {type_label(@type)}
    </span>
    """
  end

  @avatar_colors [
    "bg-sky-100 dark:bg-sky-400/20",
    "bg-violet-100 dark:bg-violet-400/20",
    "bg-emerald-100 dark:bg-emerald-400/20",
    "bg-amber-100 dark:bg-amber-400/20",
    "bg-rose-100 dark:bg-rose-400/20",
    "bg-teal-100 dark:bg-teal-400/20"
  ]

  @doc "Round avatar with the user's initials."
  attr :user, User, required: true
  attr :size, :atom, default: :md, values: [:sm, :md]

  def avatar(assigns) do
    ~H"""
    <span
      class={[
        "inline-grid shrink-0 place-items-center rounded-full font-semibold text-slate-700 dark:text-slate-100",
        avatar_color(@user),
        @size == :sm && "size-7 text-[11px]",
        @size == :md && "size-9 text-xs"
      ]}
      aria-hidden="true"
    >
      {initials(@user)}
    </span>
    """
  end

  defp avatar_color(%User{id: id}) when is_integer(id),
    do: Enum.at(@avatar_colors, rem(id, length(@avatar_colors)))

  defp avatar_color(_user), do: hd(@avatar_colors)

  @doc "Up to two initials from the user's name (or email)."
  def initials(%User{} = user) do
    user
    |> User.display_name()
    |> String.split(~r/[\s@._-]+/, trim: true)
    |> Enum.take(2)
    |> Enum.map_join(&String.first/1)
    |> String.upcase()
  end

  @doc "Remaining days of one absence type, with a progress bar."
  attr :balance, Balance, required: true

  def balance_card(assigns) do
    ~H"""
    <div
      id={"balance-#{@balance.type}"}
      class="rounded-box border border-base-300 bg-base-100 p-5 shadow-sm"
    >
      <div class="flex items-center justify-between">
        <.type_badge type={@balance.type} />
        <span class="text-xs text-base-content/65">{@balance.year}</span>
      </div>
      <p class="mt-3 flex items-baseline gap-1.5">
        <span class="text-3xl font-semibold tracking-tight">{@balance.available}</span>
        <span class="text-sm text-base-content/65">de {@balance.allowance} días disponibles</span>
      </p>
      <div
        class="mt-3 flex h-2 overflow-hidden rounded-full bg-base-200"
        role="img"
        aria-label={"#{days_label(@balance.approved, "aprobado")}, #{days_label(@balance.pending, "pendiente")} de aprobar"}
      >
        <div
          class={["h-full", type_color(@balance.type)]}
          style={"width: #{percent(@balance.approved, @balance.allowance)}%"}
        >
        </div>
        <div
          class={["pending-stripes h-full opacity-60", type_color(@balance.type)]}
          style={"width: #{percent(@balance.pending, @balance.allowance)}%"}
        >
        </div>
      </div>
      <p class="mt-2 text-xs text-base-content/65">
        {days_label(@balance.approved, "aprobado")} · {days_label(@balance.pending, "pendiente")}
      </p>
    </div>
    """
  end

  defp percent(_days, 0), do: 0
  defp percent(days, total), do: min(100, round(days * 100 / total))

  @doc "Friendly empty state for lists."
  attr :icon, :string, required: true
  attr :title, :string, required: true
  attr :id, :string, default: nil
  attr :class, :any, default: nil
  slot :inner_block

  def empty_state(assigns) do
    ~H"""
    <div id={@id} class={["px-6 py-12 text-center", @class]}>
      <span class="mx-auto grid size-12 place-items-center rounded-full bg-base-200">
        <.icon name={@icon} class="size-6 text-base-content/50" />
      </span>
      <h3 class="mt-4 text-sm font-semibold">{@title}</h3>
      <p class="mt-1 text-sm text-base-content/65">{render_slot(@inner_block)}</p>
    </div>
    """
  end
end
