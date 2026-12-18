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

  test "the theme is chosen in the browser, not fixed by the server", %{conn: conn} do
    html = conn |> get(~p"/users/log-in") |> html_response(200)

    assert html =~ "prefers-color-scheme: dark"
    refute html =~ ~s(data-theme="light")
  end
end
