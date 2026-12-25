defmodule GestorAusenciasWeb.LocaleTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import GestorAusencias.AccountsFixtures
  import GestorAusencias.TimeOffFixtures

  alias GestorAusencias.Accounts
  alias GestorAusencias.Accounts.{Scope, UserNotifier}
  alias GestorAusencias.{LocalDate, TimeOff}
  alias GestorAusencias.TimeOff.WorkingDays

  # A browser that asks for these languages, or for none.
  defp browser(nil), do: Phoenix.ConnTest.build_conn()
  defp browser(languages), do: put_req_header(browser(nil), "accept-language", languages)

  defp page_language(conn) do
    [_, language] = Regex.run(~r/<html[^>]* lang="(\w+)"/, html_response(conn, 200))
    language
  end

  # A Monday from next week on, with no holidays until Friday: valid for the real
  # "today" the pages use.
  defp monday_of_a_full_week(
         monday \\ LocalDate.today() |> Date.beginning_of_week() |> Date.add(14)
       ) do
    friday = Date.add(monday, 4)

    if monday.year == friday.year and WorkingDays.count(monday, friday) == 5,
      do: monday,
      else: monday |> Date.add(7) |> monday_of_a_full_week()
  end

  # The header's button, on the page at `path`.
  defp switch_language(conn, locale, path) do
    conn
    |> put_req_header("referer", "http://www.example.com" <> path)
    |> put(~p"/locale/#{locale}")
  end

  describe "the first visit" do
    for {languages, expected} <- [
          {"es-ES,es;q=0.9,en;q=0.8", "es"},
          {"es-MX", "es"},
          {"ES", "es"},
          {"en-GB,en;q=0.9,es;q=0.8", "en"},
          # Languages the app doesn't have are skipped.
          {"ca-ES,ca;q=0.9,es;q=0.8,en;q=0.7", "es"},
          {"fr-FR,fr;q=0.9", "en"},
          # The order is given by the numbers, and 0 means "not this one".
          {"en;q=0.5, es;q=0.7", "es"},
          {"es;q=0, fr", "en"},
          # Nothing usable.
          {nil, "en"},
          {"", "en"},
          {"*", "en"},
          {"es;q=lots", "en"},
          {";;,=,-", "en"}
        ] do
      test "is in #{expected} for a browser that asks for #{inspect(languages)}" do
        conn = unquote(languages) |> browser() |> get(~p"/users/log-in")

        assert page_language(conn) == unquote(expected)
      end
    end
  end

  describe "the language button" do
    test "offers the other language, in that language" do
      {:ok, lv, _html} = live(browser("es"), ~p"/users/log-in")
      assert has_element?(lv, ~s(#language[href="/locale/en"][lang="en"]), "View in English")

      {:ok, lv, _html} = live(browser("en"), ~p"/users/log-in")
      assert has_element?(lv, ~s(#language[href="/locale/es"][lang="es"]), "Ver en español")
    end

    test "goes back to the same page, with its filters" do
      path = "/cuadrante?mes=2027-02&tipo=vacaciones"
      assert browser("es") |> switch_language("en", path) |> redirected_to() == path
    end

    test "only goes back to pages of this app" do
      for referer <- [
            "https://example.org/ausencias",
            "http://www.example.com//example.org",
            "http://www.example.com/\\example.org",
            "http://www.example.com",
            "not a page"
          ] do
        conn = browser("es") |> put_req_header("referer", referer) |> put(~p"/locale/en")
        assert redirected_to(conn) == "/"
      end

      assert browser("es") |> put(~p"/locale/en") |> redirected_to() == "/"
    end

    test "is remembered over the browser's language, also after logging in and out" do
      user = set_password(user_fixture())
      login = %{"user" => %{"email" => user.email, "password" => valid_user_password()}}

      conn = browser("es") |> get(~p"/users/log-in")
      assert page_language(conn) == "es"

      conn = conn |> spanish_again() |> switch_language("en", "/users/log-in")
      assert %{max_age: max_age} = conn.resp_cookies["_gestor_ausencias_web_locale"]
      assert max_age > 300 * 24 * 60 * 60

      conn = conn |> spanish_again() |> get(~p"/users/log-in")
      assert page_language(conn) == "en"

      conn = conn |> spanish_again() |> post(~p"/users/log-in", login)
      assert Phoenix.Flash.get(conn.assigns.flash, :info) == "Welcome back!"

      conn = conn |> spanish_again() |> get(~p"/ausencias")
      assert page_language(conn) == "en"

      conn = conn |> spanish_again() |> delete(~p"/users/log-out")
      conn = conn |> spanish_again() |> get(~p"/users/log-in")
      assert page_language(conn) == "en"
      assert html_response(conn, 200) =~ "You have logged out."
    end

    test "refuses a language the app doesn't have" do
      assert_error_sent 400, fn -> browser("es") |> put("/locale/fr") end
    end

    test "ignores a cookie with a language the app doesn't have" do
      conn = browser("es") |> put_req_cookie("_gestor_ausencias_web_locale", "fr")
      assert conn |> get(~p"/users/log-in") |> page_language() == "es"
    end
  end

  # The next request of the same browser: it sends its cookies and its languages again.
  defp spanish_again(conn), do: conn |> recycle() |> put_req_header("accept-language", "es")

  describe "in English" do
    setup do
      manager = manager_fixture()
      employee = employee_fixture(manager)
      %{manager: manager, employee: employee, monday: monday_of_a_full_week()}
    end

    test "an employee's page, its form and its messages", %{employee: employee, monday: monday} do
      {:ok, lv, html} = browser("en") |> log_in_user(employee) |> live(~p"/ausencias")

      assert page_title(lv) == "My time off · Leavebird"
      assert html =~ "of 23 days available"
      assert has_element?(lv, "#nav-calendar", "Calendar")
      assert has_element?(lv, "#request-form option", "Personal leave")

      friday = Date.add(monday, 4)
      dates = fn first, last -> %{type: "vacaciones", start_date: first, end_date: last} end

      html = lv |> form("#request-form", request: dates.(friday, monday)) |> render_change()
      assert html =~ "must be on or after the start date"

      lv |> form("#request-form", request: dates.(monday, friday)) |> render_change()
      assert has_element?(lv, "#request-preview", "5 working days")

      assert has_element?(
               lv,
               "#request-preview",
               "You will have 18 days of vacation left in #{monday.year}."
             )

      html = lv |> form("#request-form", request: dates.(monday, friday)) |> render_submit()
      assert html =~ "Request sent: "

      html = lv |> form("#request-form", request: dates.(friday, friday)) |> render_change()
      from = Calendar.strftime(monday, "%-d %b %Y")
      to = Calendar.strftime(friday, "%-d %b %Y")
      assert html =~ "overlaps with your request from #{from} to #{to}"
    end

    test "one day left is said in singular", %{employee: employee, monday: monday} do
      {:ok, lv, _html} = browser("en") |> log_in_user(employee) |> live(~p"/ausencias")
      day = %{type: "asuntos_propios", start_date: monday, end_date: monday}

      lv |> form("#request-form", request: day) |> render_submit()

      two_days = %{day | start_date: Date.add(monday, 1), end_date: Date.add(monday, 2)}
      html = lv |> form("#request-form", request: two_days) |> render_change()

      assert html =~
               "you only have 1 day of personal leave left in #{monday.year}, and this request takes 2"
    end

    test "the calendar and its CSV file", %{manager: manager, employee: employee, monday: monday} do
      request_fixture(employee, %{start_date: monday, end_date: monday})
      month = Calendar.strftime(monday, "%Y-%m")
      conn = browser("en") |> log_in_user(manager)

      {:ok, lv, html} = live(conn, ~p"/cuadrante?#{[mes: month]}")
      assert has_element?(lv, "#calendar-month", Calendar.strftime(monday, "%B %Y"))
      assert html =~ "Awaiting approval"

      conn = get(conn, ~p"/cuadrante/exportar?#{[mes: month]}")
      assert response(conn, 200) =~ "Person;Type;Status;From;To;Working days;Working days in "

      assert get_resp_header(conn, "content-disposition") == [
               ~s(attachment; filename="time-off-#{month}.csv")
             ]
    end

    test "the approvals page", %{manager: manager, employee: employee, monday: monday} do
      request = request_fixture(employee, %{start_date: monday, end_date: monday})
      {:ok, lv, _html} = browser("en") |> log_in_user(manager) |> live(~p"/aprobaciones")

      assert has_element?(lv, "#pending-#{request.id}", "Requested on ")
      balance = lv |> element("#pending-#{request.id}-balance") |> render()
      assert balance =~ ~r/This would leave .*22 days<.* of vacation in #{monday.year}/s

      lv |> element("#pending-#{request.id}-add-comment") |> render_click()

      html =
        lv
        |> form("#pending-#{request.id}-form", manager_comment: "")
        |> put_submitter("#pending-#{request.id}-reject")
        |> render_submit()

      assert html =~ "Give a reason for the rejection."
    end

    test "each person gets live messages in their own language", context do
      %{manager: manager, employee: employee, monday: monday} = context
      request = request_fixture(employee, %{start_date: monday, end_date: monday})

      {:ok, english, _html} = browser("en") |> log_in_user(employee) |> live(~p"/ausencias")
      {:ok, spanish, _html} = browser("es") |> log_in_user(employee) |> live(~p"/ausencias")

      {:ok, _request} =
        TimeOff.review_request(Scope.for_user(manager), request.id, :approved, %{})

      assert render(english) =~ "approved your request for "
      assert render(spanish) =~ "ha aprobado tu solicitud del "
    end

    test "messages from pages that send you elsewhere", %{employee: employee} do
      conn = browser("en") |> get(~p"/ausencias")
      assert Phoenix.Flash.get(conn.assigns.flash, :error) == "Log in to access this page."

      assert {:error, {:redirect, %{flash: %{"error" => message}}}} =
               browser("en") |> log_in_user(employee) |> live(~p"/aprobaciones")

      assert message == "Only team managers can see this page."
    end
  end

  test "emails are in the language of the page that asks for them" do
    user = user_fixture()

    Gettext.put_locale(GestorAusencias.Gettext, "en")
    {:ok, email} = UserNotifier.deliver_login_instructions(user, "http://localhost/link")
    assert email.subject == "Your log-in link"
    assert email.text_body =~ "Hello, #{user.email}:"

    Gettext.put_locale(GestorAusencias.Gettext, "es")
    {:ok, email} = UserNotifier.deliver_login_instructions(user, "http://localhost/link")
    assert email.subject == "Tu enlace de acceso"
    assert email.text_body =~ "Hola, #{user.email}:"
  end

  test "the API answers in the language of the Accept-Language header" do
    employee = employee_fixture(manager_fixture())
    monday = monday_of_a_full_week()
    request_fixture(employee, %{start_date: monday, end_date: monday})
    token = Accounts.create_user_api_token(employee)

    for {languages, label, error} <- [
          {nil, "Vacation", "A valid API token is required"},
          {"es", "Vacaciones", "Falta un token de API válido"}
        ] do
      conn =
        languages
        |> browser()
        |> put_req_header("authorization", "Bearer " <> token)
        |> get(~p"/api/time_off_requests")

      assert %{"data" => [%{"type" => "vacaciones", "type_label" => ^label}]} =
               json_response(conn, 200)

      conn = languages |> browser() |> get(~p"/api/time_off_requests")
      assert json_response(conn, 401) == %{"error" => error}
    end
  end
end
