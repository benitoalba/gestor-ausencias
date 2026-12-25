defmodule GestorAusenciasWeb.TimeOffComponents do
  @moduledoc """
  UI building blocks for the time-off screens: badges, avatars, balance
  cards, absence bars, dates and labels. Imported into every LiveView and
  template through `GestorAusenciasWeb.html_helpers/0`.

  Tailwind only generates classes it can find written out in full in the
  source, so every colour class below is a complete literal string.
  """
  use Phoenix.Component
  use Gettext, backend: GestorAusencias.Gettext

  import GestorAusenciasWeb.CoreComponents, only: [icon: 1]

  alias GestorAusencias.Accounts.User
  alias GestorAusencias.LocalDate
  alias GestorAusencias.TimeOff.{AbsenceType, Balance, Request, WorkingDays}

  ## Dates

  # Days come before months in both languages, so only the names change.

  @doc ~S|"1 Feb 2027"|
  def format_date(%Date{} = date), do: "#{format_day(date)} #{date.year}"

  @doc ~S|"1 Feb"|
  def format_day(%Date{} = date), do: "#{date.day} #{short_month_name(date.month)}"

  @doc ~S|"1–5 Feb 2027", "28 Jan – 3 Feb 2027" or "1 Feb 2027" for a single day|
  def format_range(%Date{} = first, %Date{} = last) do
    cond do
      first == last ->
        format_date(first)

      first.year == last.year and first.month == last.month ->
        "#{first.day}–#{format_date(last)}"

      first.year == last.year ->
        "#{format_day(first)} – #{format_date(last)}"

      true ->
        "#{format_date(first)} – #{format_date(last)}"
    end
  end

  # Each list is one text to translate, because some names are the same in English
  # ("May", or the T of Tuesday and Thursday) but not in other languages.

  def month_name(month) when month in 1..12 do
    gettext(
      "January February March April May June July August September October November December"
    )
    |> nth_word(month)
  end

  defp short_month_name(month) when month in 1..12 do
    gettext("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec") |> nth_word(month)
  end

  @doc "One-letter weekday used in the calendar header (M T W T F S S)."
  def weekday_letter(%Date{} = date) do
    gettext("M T W T F S S") |> nth_word(Date.day_of_week(date))
  end

  defp nth_word(words, number), do: words |> String.split() |> Enum.at(number - 1)

  @doc "The date in Spain of a moment stored in UTC."
  def format_datetime(%DateTime{} = datetime) do
    datetime |> LocalDate.from_utc() |> format_date()
  end

  @doc ~S|"1 day" / "5 days"|
  def days_label(days), do: ngettext("1 day", "%{count} days", days)

  @doc ~S|"1 working day" / "5 working days"|
  def working_days_label(days), do: ngettext("1 working day", "%{count} working days", days)

  ## Labels

  def status_label(:pending), do: gettext("Pending")
  def status_label(:approved), do: gettext("Approved")
  def status_label(:rejected), do: gettext("Rejected")
  def status_label(:cancelled), do: gettext("Cancelled")

  def type_label(type), do: AbsenceType.label(type)

  @doc "The absence type inside a sentence: \"5 days of vacation\"."
  def type_in_sentence(type), do: type |> type_label() |> String.downcase()

  def role_label(:manager), do: gettext("Manager")
  def role_label(:employee), do: gettext("Employee")

  ## Colours

  # Colour of each absence type in the calendar and its legend: the logo's purple and
  # orange (see app.css), which colour-blind people can tell apart too.
  @type_colors %{
    vacaciones: "bg-logo-purple",
    asuntos_propios: "bg-logo-orange"
  }

  @doc "Solid background class for an absence type."
  def type_color(type), do: Map.get(@type_colors, type, "bg-slate-500")

  # The same colours, for the balance rings.
  @type_strokes %{
    vacaciones: "stroke-logo-purple",
    asuntos_propios: "stroke-logo-orange"
  }

  defp type_stroke(type), do: Map.get(@type_strokes, type, "stroke-slate-500")

  ## Components

  @doc """
  A text with some words highlighted: `*bold*` or `` `code` ``. The marks are in the
  translated text, so each language can put those words where it needs them.
  """
  attr :text, :string, required: true

  def rich_text(assigns) do
    assigns =
      assign(
        assigns,
        :pieces,
        String.split(assigns.text, ~r/\*[^*]+\*|`[^`]+`/, include_captures: true)
      )

    ~H"""
    <.rich_piece :for={piece <- @pieces} text={piece} />
    """
  end

  defp rich_piece(%{text: "*" <> _} = assigns) do
    ~H|<span class="font-medium text-base-content">{String.trim(@text, "*")}</span>|
  end

  defp rich_piece(%{text: "`" <> _} = assigns) do
    ~H|<code class="font-mono font-medium">{String.trim(@text, "`")}</code>|
  end

  defp rich_piece(assigns), do: ~H|{@text}|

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

  @doc """
  Remaining days of one absence type. The ring shows what the number says: the
  days left, then the ones waiting for approval in a lighter tone.
  """
  attr :balance, Balance, required: true

  def balance_card(assigns) do
    ~H"""
    <div
      id={"balance-#{@balance.type}"}
      class="flex items-center gap-5 rounded-box border border-base-300 bg-base-100 p-5 shadow-sm"
    >
      <div class="relative grid shrink-0 place-items-center">
        <svg viewBox="0 0 36 36" class="size-24 -rotate-90" fill="none" aria-hidden="true">
          <circle cx="18" cy="18" r="16" stroke-width="3" class="stroke-base-300" />
          <circle
            cx="18"
            cy="18"
            r="16"
            stroke-width="3"
            pathLength="100"
            stroke-dasharray={ring_dash(@balance.available, @balance.allowance)}
            class={type_stroke(@balance.type)}
          />
          <circle
            :if={@balance.pending > 0}
            cx="18"
            cy="18"
            r="16"
            stroke-width="3"
            pathLength="100"
            stroke-dasharray={ring_dash(@balance.pending, @balance.allowance)}
            stroke-dashoffset={-percent(@balance.available, @balance.allowance)}
            class={["opacity-40", type_stroke(@balance.type)]}
          />
        </svg>
        <span class="absolute text-3xl font-semibold tracking-tight tabular-nums">
          {@balance.available}
        </span>
      </div>
      <div class="min-w-0">
        <.type_badge type={@balance.type} />
        <p class="mt-1 text-sm">
          {gettext("of %{total} days available", total: @balance.allowance)}
          <span class="sr-only">{gettext("in %{year}", year: @balance.year)}</span>
        </p>
        <p class="mt-2 text-xs text-base-content/65">
          {ngettext("1 day approved", "%{count} days approved", @balance.approved)}<br />
          {ngettext("1 day pending", "%{count} days pending", @balance.pending)}
        </p>
      </div>
    </div>
    """
  end

  # A dash as long as the days, then a gap. A full ring has no dash: its two ends
  # would leave a thin line where they meet.
  defp ring_dash(days, total) do
    case percent(days, total) do
      100 -> "none"
      percent -> "#{percent} 100"
    end
  end

  defp percent(_days, 0), do: 0
  defp percent(days, total), do: (days * 100 / total) |> round() |> max(0) |> min(100)

  @doc """
  An absence as one continuous bar, from `first` to `last`: the part of it that
  is on screen. Pending absences are striped, days that don't count (weekends and
  holidays) are lighter, and an end that is cut off is square.
  """
  attr :absence, Request, required: true
  attr :first, Date, required: true
  attr :last, Date, required: true
  attr :holidays, :map, required: true
  attr :id, :string, default: nil
  attr :class, :any, default: nil

  def absence_bar(assigns) do
    # Working days and days off in turns, each with its length: one piece for a
    # whole weekend, because two would show a line between them.
    pieces =
      assigns.first
      |> Date.range(assigns.last)
      |> Enum.chunk_by(&WorkingDays.working_day?(&1, assigns.holidays))
      |> Enum.map(&{WorkingDays.working_day?(hd(&1), assigns.holidays), length(&1)})

    assigns = assign(assigns, :pieces, pieces)

    ~H"""
    <div
      id={@id}
      data-status={@absence.status}
      role="img"
      aria-label={absence_label(@absence)}
      title={absence_label(@absence)}
      class={[
        "flex overflow-hidden rounded-md",
        Date.before?(@absence.start_date, @first) && "rounded-l-none",
        Date.after?(@absence.end_date, @last) && "rounded-r-none",
        type_color(@absence.type),
        @absence.status == :pending && "pending-stripes opacity-85 dark:opacity-70",
        @class
      ]}
    >
      <span
        :for={{working?, days} <- @pieces}
        style={"flex: #{days}"}
        class={!working? && "bg-base-100/70"}
      ></span>
    </div>
    """
  end

  defp absence_label(absence) do
    Enum.join(
      [
        User.display_name(absence.user),
        type_label(absence.type),
        status_label(absence.status),
        format_range(absence.start_date, absence.end_date)
      ],
      " · "
    )
  end

  @doc """
  A few weeks in small: one line per person, with their bars.

  `rows` is a list with the absences of each person. It's a picture, without names:
  hide it from screen readers and say the same in text.
  """
  attr :first, Date, required: true
  attr :last, Date, required: true
  attr :rows, :list, required: true
  attr :holidays, :map, required: true
  attr :today, Date, default: nil, doc: "a day to highlight"
  attr :class, :any, default: nil

  def mini_calendar(assigns) do
    assigns = assign(assigns, :days, Date.range(assigns.first, assigns.last))

    ~H"""
    <div
      class={["grid items-center gap-y-1", @class]}
      style={"grid-template-columns: 2.25rem repeat(#{Enum.count(@days)}, minmax(1.25rem, 1.75rem))"}
    >
      <div
        :for={{day, column} <- Enum.with_index(@days, 2)}
        style={"grid-column: #{column}; grid-row: 1 / span #{length(@rows) + 1}"}
        class={[
          "h-full pt-1 text-center text-[10px] leading-tight",
          !WorkingDays.working_day?(day, @holidays) && "bg-base-200 text-base-content/65"
        ]}
      >
        <span class="block">{weekday_letter(day)}</span>
        <span class={["block text-xs font-medium", day == @today && "font-bold text-accent"]}>
          {day.day}
        </span>
      </div>
      <div style="grid-column: 1; grid-row: 1" class="h-8"></div>
      <%= for {absences, row} <- Enum.with_index(@rows, 2) do %>
        <div style={"grid-column: 1; grid-row: #{row}"}>
          <.avatar user={hd(absences).user} size={:sm} />
        </div>
        <div
          :for={absence <- absences}
          style={mini_position(absence, @first, @last, row)}
          class="px-0.5"
        >
          <.absence_bar
            absence={absence}
            first={Enum.max([absence.start_date, @first], Date)}
            last={Enum.min([absence.end_date, @last], Date)}
            holidays={@holidays}
            class="h-5"
          />
        </div>
      <% end %>
    </div>
    """
  end

  # Column 1 is for the avatars, so the first day is in column 2.
  defp mini_position(absence, first, last, row) do
    from = absence.start_date |> Date.diff(first) |> max(0)
    to = Enum.min([absence.end_date, last], Date) |> Date.diff(first)

    "grid-column: #{from + 2} / span #{to - from + 1}; grid-row: #{row}"
  end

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
