defmodule GestorAusenciasWeb.TimeOffLiveTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import GestorAusencias.TimeOffFixtures

  alias GestorAusencias.TimeOff
  alias GestorAusencias.TimeOff.WorkingDays
  alias GestorAusencias.Accounts.Scope

  setup %{conn: conn} do
    manager = manager_fixture()
    employee = employee_fixture(manager, name: "Ana Ruiz")
    %{conn: log_in_user(conn, employee), employee: employee, manager: manager}
  end

  # A working day a week from now: valid for the real "today" the LiveView uses.
  defp next_week, do: WorkingDays.next_working_day(Date.add(GestorAusencias.LocalDate.today(), 7))

  test "requires login" do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(build_conn(), ~p"/ausencias")
  end

  test "tells a manager without a manager that HR handles their absences", %{manager: manager} do
    {:ok, view, _html} = build_conn() |> log_in_user(manager) |> live(~p"/ausencias")

    assert has_element?(view, "#approver", "Eres responsable del equipo")
    refute has_element?(view, "#approver", "No tienes responsable")
  end

  test "doesn't offer the form to a manager whose requests nobody can review", ctx do
    {:ok, view, _html} = build_conn() |> log_in_user(ctx.manager) |> live(~p"/ausencias")
    refute has_element?(view, "#request-form")
    assert has_element?(view, "#no-request-form a[href='/aprobaciones']")

    # A manager who has a manager asks for days like everyone else.
    middle_manager = employee_fixture(ctx.manager, role: :manager)
    {:ok, view, _html} = build_conn() |> log_in_user(middle_manager) |> live(~p"/ausencias")
    assert has_element?(view, "#request-form")
  end

  test "shows the balance, who approves, and an empty list", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/ausencias")

    assert has_element?(view, "#balance-vacaciones", "23")
    assert has_element?(view, "#balance-asuntos_propios", "2")
    assert has_element?(view, "#approver", "Laura Gómez")
    assert has_element?(view, "#requests-empty")
  end

  test "previews the working days while the form is filled in", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/ausencias")
    day = next_week()

    view
    |> form("#request-form", request: %{type: "vacaciones", start_date: day, end_date: day})
    |> render_change()

    assert has_element?(view, "#request-preview", "1 día laborable")
    assert has_element?(view, "#request-preview", "Te quedarán 22 días")
  end

  test "shows validation errors in Spanish", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/ausencias")
    day = next_week()

    html =
      view
      |> form("#request-form",
        request: %{type: "vacaciones", start_date: day, end_date: Date.add(day, -1)}
      )
      |> render_submit()

    assert html =~ "debe ser igual o posterior a la fecha de inicio"
    assert has_element?(view, "#requests-empty")
  end

  test "creates a request", %{conn: conn, employee: employee} do
    {:ok, view, _html} = live(conn, ~p"/ausencias")
    day = next_week()

    view
    |> form("#request-form",
      request: %{type: "vacaciones", start_date: day, end_date: day, employee_comment: "Médico"}
    )
    |> render_submit()

    assert [request] = TimeOff.list_own_requests(Scope.for_user(employee))
    assert has_element?(view, "#requests-#{request.id}", "Médico")
    assert has_element?(view, "#requests-#{request.id}-status", "Pendiente")
    assert has_element?(view, "#flash-info", "Solicitud enviada")
  end

  test "cancels a pending request", %{conn: conn, employee: employee} do
    request = request_fixture(employee)
    {:ok, view, _html} = live(conn, ~p"/ausencias")

    view |> element("#requests-#{request.id}-cancel") |> render_click()

    assert has_element?(view, "#requests-#{request.id}-status", "Cancelada")
    refute has_element?(view, "#requests-#{request.id}-cancel")
  end

  test "cancelling a request clears the overlap error it caused", ctx do
    request = request_fixture(ctx.employee)
    {:ok, view, _html} = live(ctx.conn, ~p"/ausencias")

    dates = %{type: "vacaciones", start_date: request.start_date, end_date: request.end_date}
    view |> form("#request-form", request: dates) |> render_change()
    assert has_element?(view, "#request-form", "se solapa con tu solicitud")

    view |> element("#requests-#{request.id}-cancel") |> render_click()

    refute has_element?(view, "#request-form", "se solapa con tu solicitud")
    assert has_element?(view, "#request-preview", "Te quedarán 18 días")
  end

  test "the preview counts the days a rejection gives back", ctx do
    request = request_fixture(ctx.employee)
    {:ok, view, _html} = live(ctx.conn, ~p"/ausencias")

    dates = %{type: "vacaciones", start_date: ~D[2027-03-01], end_date: ~D[2027-03-05]}
    view |> form("#request-form", request: dates) |> render_change()
    assert has_element?(view, "#request-preview", "Te quedarán 13 días")

    scope = Scope.for_user(ctx.manager)
    {:ok, _} = TimeOff.review_request(scope, request.id, :rejected, %{manager_comment: "No"})

    assert has_element?(view, "#request-preview", "Te quedarán 18 días")
    assert has_element?(view, "#request_start_date[value='2027-03-01']")
  end

  test "an error that still applies stays after a change elsewhere", ctx do
    request = request_fixture(ctx.employee)
    {:ok, view, _html} = live(ctx.conn, ~p"/ausencias")

    dates = %{type: "vacaciones", start_date: ~D[2027-03-05], end_date: ~D[2027-03-01]}
    view |> form("#request-form", request: dates) |> render_change()
    assert has_element?(view, "#request-form .text-error", "debe ser igual o posterior")

    view |> element("#requests-#{request.id}-cancel") |> render_click()

    assert has_element?(view, "#request-form .text-error", "debe ser igual o posterior")
  end

  test "a change elsewhere doesn't add errors to a form nobody has filled in", ctx do
    request = request_fixture(ctx.employee)
    {:ok, view, _html} = live(ctx.conn, ~p"/ausencias")

    view |> element("#requests-#{request.id}-cancel") |> render_click()

    refute has_element?(view, "#request-form .text-error")
  end

  test "uses the singular for one day", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/ausencias")

    day = next_week()
    request = %{type: "asuntos_propios", start_date: day, end_date: day}
    view |> form("#request-form", request: request) |> render_change()

    assert has_element?(view, "#request-preview", "1 día laborable")
    refute has_element?(view, "#request-preview", "1 día laborables")

    assert has_element?(
             view,
             "#request-preview",
             "Te quedará 1 día de asuntos propios en #{day.year}"
           )
  end

  test "ignores an invalid year in the URL", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/ausencias?#{[anio: ["2027"]]}")
    assert has_element?(view, "#year-#{GestorAusencias.LocalDate.today().year}[aria-current]")
  end

  test "a rejection replaces the earlier approval message", ctx do
    approved = request_fixture(ctx.employee)

    rejected =
      request_fixture(ctx.employee, start_date: ~D[2027-03-01], end_date: ~D[2027-03-02])

    {:ok, view, _html} = live(ctx.conn, ~p"/ausencias")
    scope = Scope.for_user(ctx.manager)

    {:ok, _} = TimeOff.review_request(scope, approved.id, :approved)
    assert has_element?(view, "#flash-info", "ha aprobado")

    {:ok, _} = TimeOff.review_request(scope, rejected.id, :rejected, %{manager_comment: "No"})
    assert has_element?(view, "#flash-error", "ha rechazado")
    refute has_element?(view, "#flash-info")
    assert has_element?(view, "#requests-#{rejected.id}-status", "Rechazada")
  end

  test "updates live when the manager approves", ctx do
    request = request_fixture(ctx.employee)
    {:ok, view, _html} = live(ctx.conn, ~p"/ausencias")
    assert has_element?(view, "#requests-#{request.id}-status", "Pendiente")

    {:ok, _} =
      TimeOff.review_request(Scope.for_user(ctx.manager), request.id, :approved, %{
        "manager_comment" => "¡Disfruta!"
      })

    assert has_element?(view, "#requests-#{request.id}-status", "Aprobada")
    assert has_element?(view, "#requests-#{request.id}", "¡Disfruta!")
    assert has_element?(view, "#flash-info", "Laura Gómez ha aprobado")
  end
end
