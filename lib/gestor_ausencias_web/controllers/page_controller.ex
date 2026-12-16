defmodule GestorAusenciasWeb.PageController do
  use GestorAusenciasWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
