defmodule GestorAusenciasWeb.PageController do
  use GestorAusenciasWeb, :controller

  @doc "The root URL sends people to their absences, or to the login page."
  def home(conn, _params) do
    case conn.assigns.current_scope do
      %{user: %{}} -> redirect(conn, to: ~p"/ausencias")
      _ -> redirect(conn, to: ~p"/users/log-in")
    end
  end
end
