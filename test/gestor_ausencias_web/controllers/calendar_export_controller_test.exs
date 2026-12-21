defmodule GestorAusenciasWeb.CalendarExportControllerTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import GestorAusencias.TimeOffFixtures

  setup %{conn: conn} do
    manager = manager_fixture()
    ana = employee_fixture(manager, name: "Ana Ruiz")
    bea = employee_fixture(manager, name: "Bea Torres")
    outsider = employee_fixture(manager_fixture(), name: "Otra Persona")

    # Fixture requests are in February 2027.
    request_fixture(ana)

    approved_request_fixture(bea, manager,
      type: :asuntos_propios,
      start_date: ~D[2027-02-10],
      end_date: ~D[2027-02-10]
    )

    request_fixture(outsider)

    %{conn: log_in_user(conn, ana), ana: ana, bea: bea, outsider: outsider}
  end

  test "requires signing in" do
    conn = get(build_conn(), ~p"/cuadrante/exportar?mes=2027-02")

    assert redirected_to(conn) == ~p"/users/log-in"
  end

  test "signing in after an expired session opens the calendar, not the download", %{ana: ana} do
    conn = get(build_conn(), ~p"/cuadrante/exportar?#{[mes: "2027-02", empleado: ana.id]}")

    assert get_session(conn, :user_return_to) == "/cuadrante?empleado=#{ana.id}&mes=2027-02"
  end

  test "downloads the team's absences of the month as a CSV file", %{conn: conn} do
    conn = get(conn, ~p"/cuadrante/exportar?mes=2027-02")

    assert response_content_type(conn, :csv) =~ "charset=utf-8"
    assert [disposition] = get_resp_header(conn, "content-disposition")
    assert disposition =~ "attachment"
    assert disposition =~ "ausencias-2027-02.csv"

    body = response(conn, 200)
    assert body =~ "Ana Ruiz;Vacaciones;Pendiente;01/02/2027;05/02/2027;5;5\r\n"
    assert body =~ "Bea Torres;Asuntos propios;Aprobada;10/02/2027;10/02/2027;1;1\r\n"
    refute body =~ "Otra Persona"
  end

  test "applies the same filters as the calendar", %{conn: conn, bea: bea} do
    body =
      conn
      |> get(~p"/cuadrante/exportar?mes=2027-02&empleado=#{bea.id}&tipo=asuntos_propios")
      |> response(200)

    assert body =~ "Bea Torres"
    refute body =~ "Ana Ruiz"
  end

  test "ignores a person from another team in the filter", %{conn: conn, outsider: outsider} do
    body =
      conn
      |> get(~p"/cuadrante/exportar?mes=2027-02&empleado=#{outsider.id}")
      |> response(200)

    assert body =~ "Ana Ruiz"
    assert body =~ "Bea Torres"
    refute body =~ "Otra Persona"
  end

  test "has only the header row in a month without absences", %{conn: conn} do
    body = conn |> get(~p"/cuadrante/exportar?mes=2027-03") |> response(200)

    assert [_header] = body |> String.split("\r\n", trim: true)
  end
end
