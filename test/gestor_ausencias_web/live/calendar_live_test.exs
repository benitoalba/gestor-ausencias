defmodule GestorAusenciasWeb.CalendarLiveTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import GestorAusencias.TimeOffFixtures

  alias GestorAusencias.{LocalDate, TimeOff}
  alias GestorAusencias.TimeOff.WorkingDays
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

    approved =
      approved_request_fixture(ctx.bea, ctx.manager,
        type: :asuntos_propios,
        start_date: ~D[2027-02-10],
        end_date: ~D[2027-02-10]
      )

    outsider = request_fixture(ctx.outsider)

    {:ok, view, _html} = live(ctx.conn, @february)

    assert has_element?(view, "#calendar-month", "febrero 2027")
    assert has_element?(view, "#row-#{ctx.manager.id}")
    assert has_element?(view, "#row-#{ctx.ana.id}")
    assert has_element?(view, "#row-#{ctx.bea.id}")
    refute has_element?(view, "#row-#{ctx.outsider.id}")

    assert has_element?(view, "#row-#{ctx.ana.id} #absence-#{pending.id}[data-status=pending]")
    assert has_element?(view, "#row-#{ctx.bea.id} #absence-#{approved.id}[data-status=approved]")
    refute has_element?(view, "#absence-#{outsider.id}")
    assert has_element?(view, "#row-#{ctx.ana.id} td:last-child", "5")
    assert has_element?(view, "#row-#{ctx.manager.id} td:last-child", "0")
  end

  test "an absence over two months has a bar in each one, with its days there", ctx do
    # Friday 29 January to Tuesday 2 February.
    request = request_fixture(ctx.ana, start_date: ~D[2027-01-29], end_date: ~D[2027-02-02])

    {:ok, view, _html} = live(ctx.conn, "/cuadrante?mes=2027-01")
    # The bar starts in the cell of the 29th and covers three days.
    assert has_element?(view, "#row-#{ctx.ana.id} td:nth-of-type(29) #absence-#{request.id}")
    assert view |> element("#row-#{ctx.ana.id} td.relative") |> render() =~ "calc(300% - 2px)"
    assert has_element?(view, "#row-#{ctx.ana.id} td:last-child", "1")

    view |> element("#next-month") |> render_click()
    assert has_element?(view, "#row-#{ctx.ana.id} td:nth-of-type(1) #absence-#{request.id}")
    assert view |> element("#row-#{ctx.ana.id} td.relative") |> render() =~ "calc(200% - 2px)"
    assert has_element?(view, "#row-#{ctx.ana.id} td:last-child", "2")
  end

  describe "who is away" do
    # The real "today", which the page uses. The requests are made as if long ago.
    defp request_on(user, first, last) do
      {:ok, request} =
        TimeOff.create_request(
          Scope.for_user(user),
          %{type: :vacaciones, start_date: first, end_date: last},
          today: ~D[2026-01-01]
        )

      request
    end

    defp approve(request, manager) do
      {:ok, request} = TimeOff.review_request(Scope.for_user(manager), request.id, :approved)
      request
    end

    test "lists the next two weeks, whatever month and person are on screen", ctx do
      soon = WorkingDays.next_working_day(Date.add(LocalDate.today(), 5))
      later = WorkingDays.next_working_day(Date.add(LocalDate.today(), 20))
      request = request_on(ctx.bea, soon, soon)
      far = request_on(ctx.bea, later, later)
      outsider = request_on(ctx.outsider, soon, soon)

      {:ok, view, _html} = live(ctx.conn, "/cuadrante?mes=2027-02&empleado=#{ctx.ana.id}")

      assert has_element?(view, "#upcoming-#{request.id}", "Bea Torres")
      assert has_element?(view, "#upcoming-#{request.id}", "Pendiente")
      refute has_element?(view, "#upcoming-#{far.id}")
      refute has_element?(view, "#upcoming-#{outsider.id}")

      approve(request, ctx.manager)
      refute has_element?(view, "#upcoming-#{request.id}", "Pendiente")
    end

    test "lists who is away today once it is approved", ctx do
      today = LocalDate.today()

      if WorkingDays.working_day?(today) do
        request = request_on(ctx.bea, today, today)
        {:ok, view, _html} = live(ctx.conn, ~p"/cuadrante")
        assert has_element?(view, "#away-today", "Hoy no falta nadie")

        approve(request, ctx.manager)
        assert has_element?(view, "#away-#{request.id}", "Bea Torres")
        assert has_element?(view, "#away-#{request.id}", "Solo queda hoy")
      else
        {:ok, view, _html} = live(ctx.conn, ~p"/cuadrante")
        assert has_element?(view, "#away-today", "Hoy no es laborable")
      end
    end
  end

  test "filters by person and by type, keeping them in the URL", ctx do
    anas = request_fixture(ctx.ana)

    beas =
      approved_request_fixture(ctx.bea, ctx.manager,
        type: :asuntos_propios,
        start_date: ~D[2027-02-10],
        end_date: ~D[2027-02-10]
      )

    {:ok, view, _html} = live(ctx.conn, @february)

    view |> form("#calendar-filters", filters: %{tipo: "asuntos_propios"}) |> render_change()
    assert patched_params(view) == %{"mes" => "2027-02", "tipo" => "asuntos_propios"}
    refute has_element?(view, "#absence-#{anas.id}")
    assert has_element?(view, "#absence-#{beas.id}")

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

    month = LocalDate.today()
    assert has_element?(view, "#calendar-month", "#{month.year}")
  end

  test "a month outside the calendar's range shows the current one", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/cuadrante?mes=99999999-01")
    assert has_element?(view, "#calendar-month", "#{LocalDate.today().year}")
  end

  test "updates live when a request is approved", ctx do
    request = request_fixture(ctx.bea)
    {:ok, view, _html} = live(ctx.conn, @february)
    assert has_element?(view, "#absence-#{request.id}[data-status=pending]")

    {:ok, _} = TimeOff.review_request(Scope.for_user(ctx.manager), request.id, :approved)

    assert has_element?(view, "#absence-#{request.id}[data-status=approved]")
  end

  test "the export link keeps the month and filters on screen", ctx do
    {:ok, view, _html} = live(ctx.conn, "/cuadrante?mes=2027-02&tipo=vacaciones")

    assert has_element?(
             view,
             ~s(#export-csv[href="/cuadrante/exportar?mes=2027-02&tipo=vacaciones"])
           )
  end
end
