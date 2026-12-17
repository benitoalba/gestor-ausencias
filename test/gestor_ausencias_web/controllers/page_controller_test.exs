defmodule GestorAusenciasWeb.PageControllerTest do
  use GestorAusenciasWeb.ConnCase, async: true

  test "GET / sends visitors to the login page", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert redirected_to(conn) == ~p"/users/log-in"
  end

  describe "logged in" do
    setup :register_and_log_in_user

    test "GET / sends users to their absences", %{conn: conn} do
      conn = get(conn, ~p"/")
      assert redirected_to(conn) == ~p"/ausencias"
    end
  end
end
