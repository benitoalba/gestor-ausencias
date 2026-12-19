defmodule GestorAusenciasWeb.Toast do
  @moduledoc """
  Messages shown on top of the page, imported in every LiveView.
  """
  import Phoenix.LiveView, only: [clear_flash: 1, put_flash: 3]

  @doc """
  Shows `message` in place of any earlier one.

  `put_flash/3` replaces only a message of the same kind, so an old
  "Solicitud aprobada" would stay on screen next to a new error.
  """
  def put_toast(socket, kind, message) when kind in [:info, :error] do
    socket |> clear_flash() |> put_flash(kind, message)
  end
end
