defmodule GestorAusenciasWeb.ApprovalLiveTest do
  use GestorAusenciasWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import GestorAusencias.TimeOffFixtures

  alias GestorAusencias.{LocalDate, Repo, TimeOff}
  alias GestorAusencias.Accounts.Scope
  alias GestorAusencias.TimeOff.WorkingDays

  setup %{conn: conn} do
    manager = manager_fixture()
    ana = employee_fixture(manager, name: "Ana Ruiz")
    bea = employee_fixture(manager, name: "Bea Torres")
    %{conn: log_in_user(conn, manager), manager: manager, ana: ana, bea: bea}
  end

  # The comment field only shows when it is asked for.
  defp open_comment(view, request) do
    view |> element("#pending-#{request.id}-add-comment") |> render_click()
  end

  # The text a person reads, without tags or line breaks.
  defp squish(html) do
    html |> String.replace(~r/<[^>]*>/, " ") |> String.split() |> Enum.join(" ")
  end

  test "employees are sent back to their own page", %{ana: ana} do
    conn = log_in_user(build_conn(), ana)

    assert {:error, {:redirect, %{to: "/ausencias", flash: %{"error" => message}}}} =
             live(conn, ~p"/aprobaciones")

    assert message =~ "Solo los responsables"
  end

  test "the navigation shows Aprobaciones to managers only", %{conn: conn, ana: ana} do
    {:ok, view, _html} = live(conn, ~p"/ausencias")
    assert has_element?(view, "#nav-approvals")

    {:ok, view, _html} = live(log_in_user(build_conn(), ana), ~p"/ausencias")
    refute has_element?(view, "#nav-approvals")
  end

  test "shows an empty state when nothing is pending", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/aprobaciones")

    assert has_element?(view, "#pending-empty")
    assert has_element?(view, "#pending-count", "0")
  end

  test "lists pending requests and warns about overlapping absences", ctx do
    request = request_fixture(ctx.ana, start_date: ~D[2027-02-01], end_date: ~D[2027-02-05])
    request_fixture(ctx.bea, start_date: ~D[2027-02-04], end_date: ~D[2027-02-04])

    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")

    assert has_element?(view, "#pending-#{request.id}", "Ana Ruiz")
    assert has_element?(view, "#pending-#{request.id}", "18 días")
    assert has_element?(view, "#pending-#{request.id}-overlaps", "Bea Torres")
    # One bar for each of them in the small calendar.
    assert view |> element("#pending-#{request.id}-overlaps") |> render() =~
             "Ana Ruiz · Vacaciones"

    assert has_element?(view, "#pending-count", "2")
  end

  test "says how many days the person would have left", ctx do
    vacation = request_fixture(ctx.ana)

    personal =
      request_fixture(ctx.bea,
        type: :asuntos_propios,
        start_date: ~D[2027-02-01],
        end_date: ~D[2027-02-01]
      )

    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")

    assert view |> element("#pending-#{vacation.id}-balance") |> render() |> squish() =~
             "Le quedarían 18 días de vacaciones en 2027"

    assert view |> element("#pending-#{personal.id}-balance") |> render() |> squish() =~
             "Le quedaría 1 día de asuntos propios en 2027"
  end

  test "approves a request with a comment", ctx do
    request = request_fixture(ctx.ana)
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")
    refute has_element?(view, "#pending-#{request.id}-comment")
    open_comment(view, request)

    view
    |> form("#pending-#{request.id}-form", %{"manager_comment" => "¡Buen viaje!"})
    |> render_submit(%{"decision" => "approved"})

    refute has_element?(view, "#pending-#{request.id}")
    assert has_element?(view, "#recent-#{request.id}", "Aprobada")
    assert has_element?(view, "#flash-info", "Solicitud de Ana Ruiz aprobada")

    assert [%{status: :approved, manager_comment: "¡Buen viaje!"}] =
             TimeOff.list_own_requests(Scope.for_user(ctx.ana))
  end

  test "the first click on Rechazar opens the field for the reason", ctx do
    request = request_fixture(ctx.ana)
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")

    view
    |> form("#pending-#{request.id}-form")
    |> put_submitter("#pending-#{request.id}-reject")
    |> render_submit()

    assert has_element?(view, "#pending-#{request.id}-comment")
    refute has_element?(view, "#pending-#{request.id}-add-comment")
    refute has_element?(view, "#flash-error")
    assert [%{status: :pending}] = TimeOff.list_own_requests(Scope.for_user(ctx.ana))
  end

  # put_submitter/2 sends the name and value of the button itself, as a browser does.
  test "the Rechazar button rejects, also after approving another request", ctx do
    approved = request_fixture(ctx.bea)
    rejected = request_fixture(ctx.ana)
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")

    view
    |> form("#pending-#{approved.id}-form")
    |> put_submitter("#pending-#{approved.id}-approve")
    |> render_submit()

    open_comment(view, rejected)

    view
    |> form("#pending-#{rejected.id}-form", %{"manager_comment" => "Coincide con la entrega"})
    |> put_submitter("#pending-#{rejected.id}-reject")
    |> render_submit()

    assert has_element?(view, "#recent-#{approved.id}", "Aprobada")
    assert has_element?(view, "#recent-#{rejected.id}", "Rechazada")
    assert has_element?(view, "#recent-#{rejected.id}", "Coincide con la entrega")
    assert has_element?(view, "#flash-info", "Solicitud de Ana Ruiz rechazada")

    assert [%{status: :rejected, manager_comment: "Coincide con la entrega"}] =
             TimeOff.list_own_requests(Scope.for_user(ctx.ana))
  end

  test "only the latest message is on screen", ctx do
    first = request_fixture(ctx.bea)
    second = request_fixture(ctx.ana)
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")

    view
    |> form("#pending-#{first.id}-form")
    |> put_submitter("#pending-#{first.id}-approve")
    |> render_submit()

    open_comment(view, second)

    # "Solicitud de Bea Torres aprobada" must not stay next to this error.
    reject = fn comment ->
      view
      |> form("#pending-#{second.id}-form", %{"manager_comment" => comment})
      |> put_submitter("#pending-#{second.id}-reject")
      |> render_submit()
    end

    reject.("")
    assert has_element?(view, "#flash-error", "Indica el motivo del rechazo")
    refute has_element?(view, "#flash-info")

    reject.("Sin cobertura")
    assert has_element?(view, "#flash-info", "rechazada")
    refute has_element?(view, "#flash-error")
  end

  test "a comment being written survives other changes in the team", ctx do
    request = request_fixture(ctx.ana)
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")
    open_comment(view, request)

    view
    |> form("#pending-#{request.id}-form", %{"manager_comment" => "A medio escribir"})
    |> render_change()

    other = request_fixture(ctx.bea)
    assert has_element?(view, "#pending-#{other.id}")
    assert has_element?(view, "#pending-#{request.id}-comment", "A medio escribir")
    refute has_element?(view, "#pending-#{other.id}-comment")
  end

  test "a comment that is too long is kept, to shorten it", ctx do
    request = request_fixture(ctx.ana)
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")
    open_comment(view, request)
    comment = String.duplicate("a", 501)

    view
    |> form("#pending-#{request.id}-form", %{"manager_comment" => comment})
    |> put_submitter("#pending-#{request.id}-reject")
    |> render_submit()

    assert has_element?(view, "#flash-error")
    assert has_element?(view, "#pending-#{request.id}-comment", comment)
  end

  test "rejecting without a reason shows an error and keeps the request pending", ctx do
    request = request_fixture(ctx.ana)
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")
    open_comment(view, request)

    view
    |> form("#pending-#{request.id}-form", %{"manager_comment" => ""})
    |> render_submit(%{"decision" => "rejected"})

    assert has_element?(view, "#flash-error", "Indica el motivo del rechazo")
    assert has_element?(view, "#pending-#{request.id}")
  end

  describe "undoing a decision" do
    # The page uses the real "today", and a started absence can't be undone, so these
    # requests are for a working day a week from now.
    setup do
      day = WorkingDays.next_working_day(Date.add(LocalDate.today(), 7))
      %{day: day, dates: [start_date: day, end_date: day]}
    end

    test "the request goes back to the pending ones, without its old comment", ctx do
      request = rejected_request_fixture(ctx.ana, ctx.manager, ctx.dates)
      {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")
      assert has_element?(view, "#recent-#{request.id}", "Coincide con la entrega")
      assert has_element?(view, "#pending-count", "0")

      view |> element("#recent-#{request.id}-undo") |> render_click()

      assert has_element?(
               view,
               "#flash-info",
               "La solicitud de Ana Ruiz vuelve a estar pendiente"
             )

      assert has_element?(view, "#pending-count", "1")
      refute has_element?(view, "#recent-#{request.id}")
      refute has_element?(view, "#pending-#{request.id}", "Coincide con la entrega")

      view |> element("#pending-#{request.id}-form") |> render_submit(%{"decision" => "approved"})
      assert has_element?(view, "#recent-#{request.id}", "Aprobada")
      assert has_element?(view, "#recent-#{request.id}-undo")
    end

    test "says why when the employee has asked for those days again", ctx do
      request = rejected_request_fixture(ctx.ana, ctx.manager, ctx.dates)
      request_fixture(ctx.ana, ctx.dates)
      {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")

      view |> element("#recent-#{request.id}-undo") |> render_click()

      day = Calendar.strftime(ctx.day, "%d/%m/%Y")

      assert has_element?(
               view,
               "#flash-error",
               "No se puede deshacer: la persona ya tiene otra solicitud del #{day} al #{day}."
             )

      assert has_element?(view, "#recent-#{request.id}", "Rechazada")
    end

    test "there is no button once the absence has started", ctx do
      request = approved_request_fixture(ctx.ana, ctx.manager, ctx.dates)
      yesterday = Date.add(LocalDate.today(), -1)
      Repo.update!(Ecto.Changeset.change(request, start_date: yesterday))

      {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")
      assert has_element?(view, "#recent-#{request.id}", "Aprobada")
      refute has_element?(view, "#recent-#{request.id}-undo")
    end
  end

  test "new requests appear without reloading", ctx do
    {:ok, view, _html} = live(ctx.conn, ~p"/aprobaciones")
    assert has_element?(view, "#pending-empty")

    request = request_fixture(ctx.ana)

    assert has_element?(view, "#pending-#{request.id}")
  end
end
