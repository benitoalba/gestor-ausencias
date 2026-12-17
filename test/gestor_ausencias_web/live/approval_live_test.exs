defmodule GestorAusenciasWeb.ApprovalLiveTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import GestorAusencias.TimeOffFixtures

  alias GestorAusencias.TimeOff
  alias GestorAusencias.Accounts.Scope

  setup %{conn: conn} do
    manager = manager_fixture()
    ana = employee_fixture(manager, name: "Ana Ruiz")
    bea = employee_fixture(manager, name: "Bea Torres")
    %{conn: log_in_user(conn, manager), manager: manager, ana: ana, bea: bea}
  end

  test "employees are sent back to their own page", %{ana: ana} do
    conn = log_in_user(build_conn(), ana)

    assert {:error, {:redirect, %{to: "/ausencias", flash: %{"error" => message}}}} =
             live(conn, ~p"/aprobaciones")

    assert message =~ "Solo los responsables"
  end

  test "the navigation shows Aprobaciones to managers only", %{conn: conn, ana: ana} do
    {:ok, view, _html} = live(conn, ~p"/ausencias")
    assert has_element?(view, "#nav-approvals")

    {:ok, view, _html} = live(log_in_user(build_conn(), ana), ~p"/ausencias")
    refute has_element?(view, "#nav-approvals")
  end

  test "shows an empty state when nothing is pending", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/aprobaciones")

    assert has_element?(view, "#pending-empty")
    assert has_element?(view, "#pending-count", "0")
  end

  test "lists pending requests and warns about overlapping absences", ctx do
    request = request_fixture(ctx.ana, start_date: ~D[2027-02-01], end_date: ~D[2027-02-05])
    request_fixture(ctx.bea, start_date: ~D[2027-02-04], end_date: ~D[2027-02-04])

    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")

    assert has_element?(view, "#pending-#{request.id}", "Ana Ruiz")
    assert has_element?(view, "#pending-#{request.id}", "18 días")
    assert has_element?(view, "#pending-#{request.id}-overlaps", "Bea Torres")
    assert has_element?(view, "#pending-count", "2")
  end

  test "approves a request with a comment", ctx do
    request = request_fixture(ctx.ana)
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")

    view
    |> form("#pending-#{request.id}-form", %{"manager_comment" => "¡Buen viaje!"})
    |> render_submit(%{"decision" => "approved"})

    refute has_element?(view, "#pending-#{request.id}")
    assert has_element?(view, "#recent-#{request.id}", "Aprobada")
    assert has_element?(view, "#flash-info", "Solicitud de Ana Ruiz aprobada")

    assert [%{status: :approved, manager_comment: "¡Buen viaje!"}] =
             TimeOff.list_own_requests(Scope.for_user(ctx.ana))
  end

  test "rejecting without a reason shows an error and keeps the request pending", ctx do
    request = request_fixture(ctx.ana)
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")

    view
    |> form("#pending-#{request.id}-form", %{"manager_comment" => ""})
    |> render_submit(%{"decision" => "rejected"})

    assert has_element?(view, "#flash-error", "Indica el motivo del rechazo")
    assert has_element?(view, "#pending-#{request.id}")
  end

  test "new requests appear without reloading", ctx do
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")
    assert has_element?(view, "#pending-empty")

    request = request_fixture(ctx.ana)

    assert has_element?(view, "#pending-#{request.id}")
  end
end
