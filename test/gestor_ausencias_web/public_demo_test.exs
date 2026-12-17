defmodule GestorAusenciasWeb.PublicDemoTest do
  # Not async: it changes application config that other tests read.
  use GestorAusenciasWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import GestorAusencias.AccountsFixtures

  alias GestorAusencias.{Accounts, Repo}
  alias GestorAusencias.Accounts.UserToken

  @new_password "una contraseña nueva"

  setup do
    Application.put_env(:gestor_ausencias, :demo_accounts, true)
    Application.put_env(:gestor_ausencias, :public_demo, true)

    on_exit(fn ->
      Application.delete_env(:gestor_ausencias, :demo_accounts)
      Application.delete_env(:gestor_ausencias, :public_demo)
    end)
  end

  describe "login page" do
    test "offers password login only and explains the daily reset", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/log-in")

      assert has_element?(lv, "#login_form_password")
      refute has_element?(lv, "#login_form_magic")
      assert has_element?(lv, "#demo-reset-note")
    end

    test "does not send magic links", %{conn: conn} do
      user = user_fixture()
      {:ok, lv, _html} = live(conn, ~p"/users/log-in")

      html = render_submit(lv, "submit_magic", %{"user" => %{"email" => user.email}})

      assert html =~ "no se envían correos"
      refute Repo.get_by(UserToken, user_id: user.id, context: "login")
    end
  end

  describe "account settings" do
    setup %{conn: conn} do
      user = set_password(user_fixture())
      %{conn: log_in_user(conn, user), user: user}
    end

    test "hide the email and password forms", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/settings")

      assert has_element?(lv, "#demo-locked")
      refute has_element?(lv, "#email_form")
      refute has_element?(lv, "#password_form")
      assert has_element?(lv, "#create-api-token")
    end

    test "refuse email and password changes", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/users/settings")

      params = %{"password" => @new_password, "password_confirmation" => @new_password}

      assert render_submit(lv, "update_password", %{"user" => params}) =~
               "En la demo no se pueden"

      assert render_submit(lv, "update_email", %{"user" => %{"email" => unique_user_email()}}) =~
               "En la demo no se pueden"

      assert Accounts.get_user_by_email_and_password(user.email, valid_user_password())
    end

    test "refuse a password change posted directly", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/users/update-password", %{
          "user" => %{"password" => @new_password, "password_confirmation" => @new_password}
        })

      assert redirected_to(conn) == ~p"/users/settings"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "En la demo no se pueden"
      assert Accounts.get_user_by_email_and_password(user.email, valid_user_password())
    end
  end
end
