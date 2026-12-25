defmodule GestorAusenciasWeb.LayoutsTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import GestorAusencias.AccountsFixtures

  alias GestorAusencias.Accounts.UserNotifier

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

  test "the header has the logo, with a version for each theme", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/users/log-in")

    for image <- ~w(logo.webp logo-dark.webp) do
      assert has_element?(lv, ~s(#home-link img[src="/images/#{image}"]))

      assert <<"RIFF", _size::32, "WEBP", _rest::binary>> =
               build_conn() |> get("/images/#{image}") |> response(200)
    end

    refute has_element?(lv, "#tab-bar")
  end

  test "the header, the browser tab and the emails show the app's name", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/users/log-in")

    assert has_element?(lv, "#home-link", "Leavebird")
    assert has_element?(lv, "#home-link", "Gestor de ausencias")
    assert page_title(lv) == "Iniciar sesión · Leavebird"

    {:ok, email} = UserNotifier.deliver_login_instructions(user_fixture(), "http://localhost")
    assert {"Leavebird", _address} = email.from
  end

  test "the theme is chosen in the browser, not fixed by the server", %{conn: conn} do
    html = conn |> get(~p"/users/log-in") |> html_response(200)

    assert html =~ "prefers-color-scheme: dark"
    refute html =~ ~s(data-theme="light")
  end

  test "the font comes from the app, not from another site", %{conn: conn} do
    html = conn |> get(~p"/users/log-in") |> html_response(200)
    assert html =~ ~s(rel="preload" href="/fonts/figtree.woff2")

    font = build_conn() |> get(~p"/fonts/figtree.woff2") |> response(200)
    assert <<"wOF2", _rest::binary>> = font
  end

  test "the browser tab shows the logo's bird", %{conn: conn} do
    html = conn |> get(~p"/users/log-in") |> html_response(200)
    assert html =~ ~s(rel="icon" href="/images/favicon.png")
    assert html =~ ~s(rel="apple-touch-icon")

    png = build_conn() |> get(~p"/images/favicon.png") |> response(200)
    assert <<0x89, "PNG", _rest::binary>> = png

    ico = build_conn() |> get(~p"/favicon.ico") |> response(200)
    assert <<0, 0, 1, 0, 3, 0, _rest::binary>> = ico
  end
end
