defmodule GestorAusenciasWeb.API.TimeOffRequestController do
  @moduledoc """
  Read-only JSON API for time-off requests.

      GET /api/time_off_requests?status=approved&year=2027
      GET /api/time_off_requests/:id

  Requires `Authorization: Bearer <token>` (see `UserAuth.require_api_user/2`).
  Employees get their own requests; managers also get their direct reports'.
  """
  use GestorAusenciasWeb, :controller

  alias GestorAusencias.TimeOff
  alias GestorAusencias.TimeOff.Request

  def index(conn, params) do
    case parse_filters(params) do
      {:ok, filters} ->
        requests = TimeOff.list_visible_requests(conn.assigns.current_scope, filters)
        render(conn, :index, requests: requests)

      {:error, message} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: message})
    end
  end

  # The largest id PostgreSQL can hold (bigint): a larger one can't be queried.
  @max_id 9_223_372_036_854_775_807

  def show(conn, %{"id" => id}) do
    with {id, ""} when id in 1..@max_id <- Integer.parse(id),
         %Request{} = request <- TimeOff.get_visible_request(conn.assigns.current_scope, id) do
      render(conn, :show, request: request)
    else
      _ ->
        conn
        |> put_status(:not_found)
        |> json(%{error: gettext("It doesn't exist or you don't have access")})
    end
  end

  @statuses Enum.map(Ecto.Enum.values(Request, :status), &to_string/1)

  defp parse_filters(params) do
    with {:ok, status} <- parse_status(params["status"]),
         {:ok, year} <- parse_year(params["year"]) do
      {:ok, %{status: status, year: year}}
    end
  end

  defp parse_status(nil), do: {:ok, nil}
  defp parse_status(status) when status in @statuses, do: {:ok, String.to_existing_atom(status)}

  defp parse_status(_status),
    do: {:error, gettext("status must be one of: %{values}", values: Enum.join(@statuses, ", "))}

  defp parse_year(nil), do: {:ok, nil}

  defp parse_year(year) do
    case is_binary(year) && Integer.parse(year) do
      {year, ""} when year in 2000..2100 -> {:ok, year}
      _ -> {:error, gettext("year must be a year, for example 2027")}
    end
  end
end
