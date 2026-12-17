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
  end
end
