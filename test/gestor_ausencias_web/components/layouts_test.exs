defmodule GestorAusenciasWeb.LayoutsTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import GestorAusencias.AccountsFixtures

  test "the header has the light/dark button when signed out", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/users/log-in")

    assert has_element?(lv, "#theme-toggle[phx-click*='phx:toggle-theme']")
    refute has_element?(lv, "#log-out")
  end

  test "the header has the light/dark button when signed in", %{conn: conn} do
    conn = log_in_user(conn, user_fixture())
    {:ok, lv, _html} = live(conn, ~p"/ausencias")

    assert has_element?(lv, "#theme-toggle")
    assert has_element?(lv, "#log-out")
  end

  test "phones get a tab bar with labels; Aprobaciones only for managers", %{conn: conn} do
    manager = GestorAusencias.TimeOffFixtures.manager_fixture()
    employee = GestorAusencias.TimeOffFixtures.employee_fixture(manager)

    {:ok, lv, _html} = conn |> log_in_user(employee) |> live(~p"/cuadrante")
    assert has_element?(lv, "#tab-requests", "Mis ausencias")
    assert has_element?(lv, ~s(#tab-calendar[aria-current="page"]), "Cuadrante")
    refute has_element?(lv, "#tab-approvals")

    {:ok, lv, _html} = build_conn() |> log_in_user(manager) |> live(~p"/ausencias")
    assert has_element?(lv, "#tab-approvals", "Aprobaciones")
  end

  test "the logo is a monogram, not an icon that looks like a button", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/users/log-in")

    assert has_element?(lv, "#home-link", "GA")
    refute has_element?(lv, "#tab-bar")
  end

  test "the theme is chosen in the browser, not fixed by the server", %{conn: conn} do
    html = conn |> get(~p"/users/log-in") |> html_response(200)

    assert html =~ "prefers-color-scheme: dark"
    refute html =~ ~s(data-theme="light")
  end

  test "the browser tab shows the GA icon", %{conn: conn} do
    html = conn |> get(~p"/users/log-in") |> html_response(200)
    assert html =~ ~s(rel="icon" href="/images/favicon.svg")
    assert html =~ ~s(rel="apple-touch-icon")

    svg = build_conn() |> get(~p"/images/favicon.svg") |> response(200)
    assert svg =~ ">GA</text>"

    ico = build_conn() |> get(~p"/favicon.ico") |> response(200)
    assert <<0, 0, 1, 0, 3, 0, _rest::binary>> = ico
  end
end
