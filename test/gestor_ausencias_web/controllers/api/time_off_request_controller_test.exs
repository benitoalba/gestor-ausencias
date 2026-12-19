defmodule GestorAusenciasWeb.API.TimeOffRequestControllerTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import GestorAusencias.TimeOffFixtures

  alias GestorAusencias.Accounts

  setup do
    manager = manager_fixture()
    ana = employee_fixture(manager, name: "Ana Ruiz")
    bea = employee_fixture(manager, name: "Bea Torres")
    %{manager: manager, ana: ana, bea: bea}
  end

  defp authed(conn, user) do
    token = Accounts.create_user_api_token(user)

    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer #{token}")
  end

  describe "authentication" do
    test "returns 401 without a token", %{conn: conn} do
      conn = get(conn, ~p"/api/time_off_requests")

      assert json_response(conn, 401) == %{"error" => "Falta un token de API válido"}
      assert get_resp_header(conn, "www-authenticate") == [~s(Bearer realm="api")]
    end

    test "returns 401 with an unknown token", %{conn: conn} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer not-a-real-token")
        |> get(~p"/api/time_off_requests")

      assert json_response(conn, 401)
    end

    test "a browser session is not enough", %{conn: conn, ana: ana} do
      conn = conn |> log_in_user(ana) |> get(~p"/api/time_off_requests")

      assert json_response(conn, 401)
    end
  end

  describe "GET /api/time_off_requests" do
    test "an employee gets only their own requests", %{conn: conn, ana: ana, bea: bea} do
      request = request_fixture(ana)
      request_fixture(bea)

      conn = conn |> authed(ana) |> get(~p"/api/time_off_requests")

      assert %{"data" => [json]} = json_response(conn, 200)

      assert json == %{
               "id" => request.id,
               "type" => "vacaciones",
               "type_label" => "Vacaciones",
               "start_date" => "2027-02-01",
               "end_date" => "2027-02-05",
               "working_days" => 5,
               "status" => "pending",
               "employee" => %{"id" => ana.id, "name" => "Ana Ruiz"},
               "employee_comment" => nil,
               "manager_comment" => nil,
               "reviewed_at" => nil,
               "requested_at" => DateTime.to_iso8601(request.inserted_at)
             }
    end

    test "a manager gets their team's requests, filtered", ctx do
      request_fixture(ctx.ana)
      approved = approved_request_fixture(ctx.bea, ctx.manager)

      conn = authed(build_conn(), ctx.manager)
      assert %{"data" => data} = conn |> get(~p"/api/time_off_requests") |> json_response(200)
      assert length(data) == 2

      assert %{"data" => [%{"id" => id}]} =
               conn
               |> get(~p"/api/time_off_requests?status=approved&year=2027")
               |> json_response(200)

      assert id == approved.id
    end

    test "rejects invalid filters with 400", %{conn: conn, ana: ana} do
      conn = authed(conn, ana)

      assert %{"error" => "status debe ser uno de:" <> _} =
               conn |> get(~p"/api/time_off_requests?status=deleted") |> json_response(400)

      assert %{"error" => "year debe ser" <> _} =
               conn |> get(~p"/api/time_off_requests?year=abc") |> json_response(400)
    end
  end

  describe "odd parameters" do
    test "a year sent as a list is a 400", %{conn: conn, ana: ana} do
      conn = conn |> authed(ana) |> get(~p"/api/time_off_requests?year[]=2027")
      assert %{"error" => "year debe ser" <> _} = json_response(conn, 400)
    end

    test "an id too large for the database is a 404", %{conn: conn, ana: ana} do
      conn = conn |> authed(ana) |> get(~p"/api/time_off_requests/99999999999999999999")
      assert %{"error" => _} = json_response(conn, 404)
    end
  end

  describe "GET /api/time_off_requests/:id" do
    test "returns a visible request", %{conn: conn, ana: ana} do
      request = request_fixture(ana)

      conn = conn |> authed(ana) |> get(~p"/api/time_off_requests/#{request.id}")

      assert %{"data" => %{"id" => id, "status" => "pending"}} = json_response(conn, 200)
      assert id == request.id
    end

    test "returns 404 for someone else's request", %{conn: conn, ana: ana, bea: bea} do
      request = request_fixture(bea)

      conn = conn |> authed(ana) |> get(~p"/api/time_off_requests/#{request.id}")

      assert json_response(conn, 404) == %{"error" => "No existe o no tienes acceso"}
    end
  end
end
