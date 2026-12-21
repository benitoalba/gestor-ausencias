defmodule GestorAusenciasWeb.CalendarLiveTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import GestorAusencias.TimeOffFixtures

  alias GestorAusencias.TimeOff
  alias GestorAusencias.Accounts.Scope

  setup %{conn: conn} do
    manager = manager_fixture()
    ana = employee_fixture(manager, name: "Ana Ruiz")
    bea = employee_fixture(manager, name: "Bea Torres")
    outsider = employee_fixture(manager_fixture(), name: "Otra Persona")

    %{conn: log_in_user(conn, ana), manager: manager, ana: ana, bea: bea, outsider: outsider}
  end

  # The query params of the last push_patch, whatever their order.
  defp patched_params(view) do
    view |> assert_patch() |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
  end

  # Fixture requests are in February 2027.
  @february "/cuadrante?mes=2027-02"

  test "shows one row per team member and their absences", ctx do
    pending = request_fixture(ctx.ana, start_date: ~D[2027-02-01], end_date: ~D[2027-02-05])

    approved_request_fixture(ctx.bea, ctx.manager,
      type: :asuntos_propios,
      start_date: ~D[2027-02-10],
      end_date: ~D[2027-02-10]
    )

    request_fixture(ctx.outsider)

    {:ok, view, _html} = live(ctx.conn, @february)

    assert has_element?(view, "#calendar-month", "febrero 2027")
    assert has_element?(view, "#row-#{ctx.manager.id}")
    assert has_element?(view, "#row-#{ctx.ana.id}")
    assert has_element?(view, "#row-#{ctx.bea.id}")
    refute has_element?(view, "#row-#{ctx.outsider.id}")

    assert has_element?(view, "#cell-#{ctx.ana.id}-2027-02-01[data-status=pending]")
    assert has_element?(view, "#cell-#{ctx.bea.id}-2027-02-10[data-status=approved]")
    refute has_element?(view, "#cell-#{ctx.ana.id}-2027-02-08")
    assert pending.working_days == 5
  end

  test "filters by person and by type, keeping them in the URL", ctx do
    request_fixture(ctx.ana)

    approved_request_fixture(ctx.bea, ctx.manager,
      type: :asuntos_propios,
      start_date: ~D[2027-02-10],
      end_date: ~D[2027-02-10]
    )

    {:ok, view, _html} = live(ctx.conn, @february)

    view |> form("#calendar-filters", filters: %{tipo: "asuntos_propios"}) |> render_change()
    assert patched_params(view) == %{"mes" => "2027-02", "tipo" => "asuntos_propios"}
    refute has_element?(view, "#cell-#{ctx.ana.id}-2027-02-01")
    assert has_element?(view, "#cell-#{ctx.bea.id}-2027-02-10")

    view
    |> form("#calendar-filters", filters: %{tipo: "", empleado: ctx.ana.id})
    |> render_change()

    assert patched_params(view) == %{"mes" => "2027-02", "empleado" => "#{ctx.ana.id}"}
    assert has_element?(view, "#row-#{ctx.ana.id}")
    refute has_element?(view, "#row-#{ctx.bea.id}")
  end

  test "navigates between months", %{conn: conn} do
    {:ok, view, _html} = live(conn, @february)

    view |> element("#next-month") |> render_click()
    assert has_element?(view, "#calendar-month", "marzo 2027")

    view |> element("#prev-month") |> render_click()
    view |> element("#prev-month") |> render_click()
    assert has_element?(view, "#calendar-month", "enero 2027")
    assert has_element?(view, "#month-holidays", "Epifanía del Señor")
  end

  test "ignores invalid URL params", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/cuadrante?mes=nope&empleado=999999&tipo=hack")

    month = GestorAusencias.LocalDate.today()
    assert has_element?(view, "#calendar-month", "#{month.year}")
  end

  test "a month outside the calendar's range shows the current one", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/cuadrante?mes=99999999-01")
    assert has_element?(view, "#calendar-month", "#{GestorAusencias.LocalDate.today().year}")
  end

  test "updates live when a request is approved", ctx do
    request = request_fixture(ctx.bea)
    {:ok, view, _html} = live(ctx.conn, @february)
    assert has_element?(view, "#cell-#{ctx.bea.id}-2027-02-01[data-status=pending]")

    {:ok, _} = TimeOff.review_request(Scope.for_user(ctx.manager), request.id, :approved)

    assert has_element?(view, "#cell-#{ctx.bea.id}-2027-02-01[data-status=approved]")
  end

  test "the export link keeps the month and filters on screen", ctx do
    {:ok, view, _html} = live(ctx.conn, "/cuadrante?mes=2027-02&tipo=vacaciones")

    assert has_element?(
             view,
             ~s(#export-csv[href="/cuadrante/exportar?mes=2027-02&tipo=vacaciones"])
           )
  end
end
