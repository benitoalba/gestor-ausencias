defmodule GestorAusenciasWeb.CalendarExportController do
  @moduledoc """
  Downloads the team calendar as CSV (`GET /cuadrante/exportar`), for the
  month and filters in the URL, exactly as `CalendarLive.Index` shows them.
  The data comes from the same scoped query, so nobody can export another
  team's absences.
  """
  use GestorAusenciasWeb, :controller

  alias GestorAusencias.{Accounts, LocalDate, TimeOff}
  alias GestorAusenciasWeb.{CalendarCSV, CalendarParams}

  def index(conn, params) do
    scope = conn.assigns.current_scope
    team = Accounts.list_team(scope.user)
    month = CalendarParams.month(params, LocalDate.today())
    filters = CalendarParams.filters(params, team)

    csv =
      scope
      |> TimeOff.list_team_absences(month, Date.end_of_month(month), filters)
      |> CalendarCSV.build(month)
      |> IO.iodata_to_binary()

    send_download(conn, {:binary, csv},
      filename: CalendarCSV.filename(month),
      content_type: "text/csv",
      charset: "utf-8"
    )
  end
end
