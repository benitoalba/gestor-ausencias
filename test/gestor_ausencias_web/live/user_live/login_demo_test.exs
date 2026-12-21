defmodule GestorAusenciasWeb.UserLive.LoginDemoTest do
  # Not async: it changes application config that other tests read.
  use GestorAusenciasWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup do
    Application.put_env(:gestor_ausencias, :demo_accounts, true)
    on_exit(fn -> Application.delete_env(:gestor_ausencias, :demo_accounts) end)
  end

  test "lists the demo accounts when enabled", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/users/log-in")

    assert has_element?(lv, "#demo-accounts", "laura@example.com")
    # Outside the public demo, magic links still work.
    assert has_element?(lv, "#login_form_magic")
    refute has_element?(lv, "#demo-reset-note")
  end

  test "someone signed in with a demo account confirms it with one click", %{conn: conn} do
    GestorAusencias.Demo.seed()
    laura = GestorAusencias.Accounts.get_user_by_email("laura@example.com")
    conn = log_in_user(conn, laura)
    {:ok, lv, _html} = live(conn, ~p"/users/log-in")

    # Only their own account: this page confirms who they are.
    refute has_element?(lv, "#demo-login-ana")
    conn = lv |> form("#demo-login-laura") |> submit_form(conn)

    assert redirected_to(conn) == ~p"/users/settings"
  end

  test "someone signed in with another account sees no demo accounts", %{conn: conn} do
    conn = log_in_user(conn, GestorAusencias.AccountsFixtures.user_fixture())
    {:ok, lv, _html} = live(conn, ~p"/users/log-in")

    refute has_element?(lv, "#demo-accounts")
  end

  test "logs in with one click", %{conn: conn} do
    GestorAusencias.Demo.seed()
    {:ok, lv, _html} = live(conn, ~p"/users/log-in")

    conn = lv |> form("#demo-login-laura") |> submit_form(conn)

    assert redirected_to(conn) == ~p"/ausencias"
    assert get_session(conn, :user_token)
  end
end
