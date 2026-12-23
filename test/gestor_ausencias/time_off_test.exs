defmodule GestorAusencias.TimeOffTest do
  use GestorAusencias.DataCase, async: true

  import GestorAusencias.TimeOffFixtures

  alias GestorAusencias.TimeOff
  alias GestorAusencias.TimeOff.{Balance, Request}
  alias GestorAusencias.Accounts.Scope

  setup do
    manager = manager_fixture()
    employee = employee_fixture(manager, name: "Ana Ruiz")
    %{manager: manager, employee: employee, scope: Scope.for_user(employee)}
  end

  defp create(scope, attrs), do: TimeOff.create_request(scope, attrs, today: today())

  describe "create_request/3" do
    test "creates a pending request and calculates the working days", %{scope: scope} do
      attrs = %{type: :vacaciones, start_date: ~D[2027-02-01], end_date: ~D[2027-02-05]}

      assert {:ok, %Request{} = request} = create(scope, attrs)
      assert request.status == :pending
      assert request.working_days == 5
      assert request.user_id == scope.user.id
    end

    test "ignores a working_days or user_id sent by the client", %{scope: scope, manager: manager} do
      attrs = %{
        type: :vacaciones,
        start_date: ~D[2027-02-01],
        end_date: ~D[2027-02-01],
        working_days: 99,
        user_id: manager.id,
        status: :approved
      }

      assert {:ok, request} = create(scope, attrs)
      assert request.working_days == 1
      assert request.user_id == scope.user.id
      assert request.status == :pending
    end

    test "requires type and dates", %{scope: scope} do
      assert {:error, changeset} = create(scope, %{})

      assert %{type: [_], start_date: [_], end_date: [_]} = errors_on(changeset)
    end

    test "rejects an end date before the start date", %{scope: scope} do
      attrs = %{type: :vacaciones, start_date: ~D[2027-02-05], end_date: ~D[2027-02-01]}

      assert {:error, changeset} = create(scope, attrs)
      assert "debe ser igual o posterior a la fecha de inicio" in errors_on(changeset).end_date
    end

    test "gives one error for an end date in an earlier year", %{scope: scope} do
      attrs = %{type: :vacaciones, start_date: ~D[2027-01-11], end_date: ~D[2026-12-30]}

      assert {:error, changeset} = create(scope, attrs)

      assert errors_on(changeset).end_date == ["debe ser igual o posterior a la fecha de inicio"]
    end

    test "rejects dates in the past", %{scope: scope} do
      attrs = %{type: :vacaciones, start_date: ~D[2026-12-28], end_date: ~D[2027-01-05]}

      assert {:error, changeset} = create(scope, attrs)
      assert "no puede ser una fecha pasada" in errors_on(changeset).start_date
    end

    test "rejects a request that spans two years", %{scope: scope} do
      attrs = %{type: :vacaciones, start_date: ~D[2027-12-27], end_date: ~D[2028-01-04]}

      assert {:error, changeset} = create(scope, attrs)
      assert [message] = errors_on(changeset).end_date
      assert message =~ "mismo año"
    end

    test "rejects years whose holidays are not configured yet", %{scope: scope} do
      # 25 December 2028 is a Monday: it would count as a working day.
      attrs = %{type: :vacaciones, start_date: ~D[2028-12-25], end_date: ~D[2028-12-25]}

      assert {:error, changeset} = create(scope, attrs)

      assert "todavía no se pueden pedir ausencias para 2028" in errors_on(changeset).start_date
    end

    test "rejects a period without working days", %{scope: scope} do
      # Saturday and Sunday
      attrs = %{type: :vacaciones, start_date: ~D[2027-02-06], end_date: ~D[2027-02-07]}

      assert {:error, changeset} = create(scope, attrs)
      assert "el periodo no incluye ningún día laborable" in errors_on(changeset).end_date
    end

    test "enforces the maximum consecutive days of each type", %{scope: scope} do
      # 1 to 26 February 2027 = 20 working days; vacaciones allows 15.
      attrs = %{type: :vacaciones, start_date: ~D[2027-02-01], end_date: ~D[2027-02-26]}

      assert {:error, changeset} = create(scope, attrs)
      assert [message] = errors_on(changeset).end_date
      assert message =~ "máximo 15 días laborables seguidos"

      # asuntos propios allows 2 in a row
      attrs = %{type: :asuntos_propios, start_date: ~D[2027-02-01], end_date: ~D[2027-02-03]}
      assert {:error, changeset} = create(scope, attrs)
      assert [message] = errors_on(changeset).end_date
      assert message =~ "máximo 2 días"
    end

    test "rejects a request overlapping the user's pending request", %{scope: scope} do
      request_fixture(scope.user, start_date: ~D[2027-02-01], end_date: ~D[2027-02-05])

      attrs = %{type: :asuntos_propios, start_date: ~D[2027-02-05], end_date: ~D[2027-02-05]}

      assert {:error, changeset} = create(scope, attrs)

      assert ["se solapa con tu solicitud del 01/02/2027 al 05/02/2027"] =
               errors_on(changeset).start_date
    end

    test "rejects a request overlapping the user's approved request", ctx do
      approved_request_fixture(ctx.employee, ctx.manager)

      attrs = %{type: :vacaciones, start_date: ~D[2027-01-28], end_date: ~D[2027-02-02]}
      assert {:error, changeset} = create(ctx.scope, attrs)
      assert [_] = errors_on(changeset).start_date
    end

    test "rejected and cancelled requests free their dates", ctx do
      rejected = request_fixture(ctx.employee)

      {:ok, _} =
        TimeOff.review_request(Scope.for_user(ctx.manager), rejected.id, :rejected, %{
          "manager_comment" => "Coincide con el cierre del proyecto"
        })

      assert {:ok, again} =
               create(ctx.scope, %{
                 type: :vacaciones,
                 start_date: ~D[2027-02-01],
                 end_date: ~D[2027-02-05]
               })

      assert {:ok, _} = TimeOff.cancel_request(ctx.scope, again.id)

      assert {:ok, _} =
               create(ctx.scope, %{
                 type: :vacaciones,
                 start_date: ~D[2027-02-03],
                 end_date: ~D[2027-02-03]
               })
    end

    test "two people can be off on the same days", ctx do
      colleague = employee_fixture(ctx.manager)
      request_fixture(colleague)

      assert {:ok, _} =
               create(ctx.scope, %{
                 type: :vacaciones,
                 start_date: ~D[2027-02-01],
                 end_date: ~D[2027-02-05]
               })
    end

    test "rejects a request larger than the remaining balance", ctx do
      # 15 working days approved (1-19 February) + 10 requested (1-12 March) > 23
      approved_request_fixture(ctx.employee, ctx.manager,
        start_date: ~D[2027-02-01],
        end_date: ~D[2027-02-19]
      )

      attrs = %{type: :vacaciones, start_date: ~D[2027-03-01], end_date: ~D[2027-03-12]}

      assert {:error, changeset} = create(ctx.scope, attrs)
      assert [message] = errors_on(changeset).end_date
      assert message =~ "solo te quedan 8 días de vacaciones en 2027"

      # 8 days still fit
      assert {:ok, _} = create(ctx.scope, %{attrs | end_date: ~D[2027-03-10]})
    end

    test "pending requests also reserve balance", %{scope: scope} do
      request_fixture(scope.user,
        type: :asuntos_propios,
        start_date: ~D[2027-02-01],
        end_date: ~D[2027-02-02]
      )

      attrs = %{type: :asuntos_propios, start_date: ~D[2027-03-01], end_date: ~D[2027-03-01]}
      assert {:error, changeset} = create(scope, attrs)
      assert [message] = errors_on(changeset).end_date
      assert message =~ "solo te quedan 0 días"
    end

    test "the database refuses overlaps even if the changeset check is skipped", %{scope: scope} do
      request_fixture(scope.user)

      # Simulates two requests arriving at the same moment: the changeset
      # doesn't know about the first one (empty :active_requests).
      changeset =
        Request.create_changeset(
          %Request{user_id: scope.user.id},
          %{type: :vacaciones, start_date: ~D[2027-02-03], end_date: ~D[2027-02-10]},
          today: today(),
          active_requests: []
        )

      assert {:error, changeset} = Repo.insert(changeset)

      assert "se solapa con otra solicitud tuya pendiente o aprobada" in errors_on(changeset).start_date
    end
  end

  test "a failed request doesn't undo the transaction it runs in", %{scope: scope} do
    # Demo.reset!/1 creates its requests inside one transaction and skips the invalid ones.
    attrs = %{type: :vacaciones, start_date: ~D[2027-02-06], end_date: ~D[2027-02-07]}

    assert {:ok, :done} =
             Repo.transact(fn ->
               assert {:error, _changeset} = create(scope, attrs)
               {:ok, :done}
             end)
  end

  describe "list_balances/2" do
    test "returns one balance per type", ctx do
      approved_request_fixture(ctx.employee, ctx.manager)

      request_fixture(ctx.employee,
        type: :asuntos_propios,
        start_date: ~D[2027-03-01],
        end_date: ~D[2027-03-01]
      )

      assert [
               %Balance{type: :vacaciones, approved: 5, pending: 0, available: 18},
               %Balance{type: :asuntos_propios, approved: 0, pending: 1, available: 1}
             ] = TimeOff.list_balances(ctx.scope, 2027)
    end
  end

  describe "cancel_request/2" do
    test "cancels the user's own pending request", %{scope: scope} do
      request = request_fixture(scope.user)

      assert {:ok, %Request{status: :cancelled}} = TimeOff.cancel_request(scope, request.id)
    end

    test "can't cancel a request that was already reviewed", ctx do
      request = approved_request_fixture(ctx.employee, ctx.manager)

      assert {:error, changeset} = TimeOff.cancel_request(ctx.scope, request.id)
      assert "esta solicitud ya no está pendiente" in errors_on(changeset).status
    end

    test "can't cancel someone else's request", ctx do
      other = request_fixture(employee_fixture(ctx.manager))

      assert_raise Ecto.NoResultsError, fn -> TimeOff.cancel_request(ctx.scope, other.id) end
    end
  end

  describe "review_request/4" do
    test "the manager approves a direct report's request with a comment", ctx do
      request = request_fixture(ctx.employee)
      manager_scope = Scope.for_user(ctx.manager)

      assert {:ok, reviewed} =
               TimeOff.review_request(manager_scope, request.id, :approved, %{
                 "manager_comment" => "¡Disfruta!"
               })

      assert reviewed.status == :approved
      assert reviewed.manager_comment == "¡Disfruta!"
      assert reviewed.reviewed_by_id == ctx.manager.id
      assert %DateTime{} = reviewed.reviewed_at
    end

    test "rejecting gives the days back", ctx do
      request = request_fixture(ctx.employee)

      {:ok, _} =
        TimeOff.review_request(Scope.for_user(ctx.manager), request.id, :rejected, %{
          "manager_comment" => "Coincide con el cierre del proyecto"
        })

      assert [%Balance{available: 23} | _] = TimeOff.list_balances(ctx.scope, 2027)
    end

    test "rejecting requires a reason", ctx do
      request = request_fixture(ctx.employee)

      assert {:error, changeset} =
               TimeOff.review_request(Scope.for_user(ctx.manager), request.id, :rejected, %{
                 "manager_comment" => ""
               })

      assert "indica el motivo del rechazo" in errors_on(changeset).manager_comment
    end

    test "a request can only be reviewed once", ctx do
      request = approved_request_fixture(ctx.employee, ctx.manager)

      assert {:error, changeset} =
               TimeOff.review_request(Scope.for_user(ctx.manager), request.id, :rejected)

      assert "esta solicitud ya no está pendiente" in errors_on(changeset).status
    end

    test "another team's manager can't review it", ctx do
      request = request_fixture(ctx.employee)
      other_manager = manager_fixture(name: "Otro Responsable")

      assert_raise Ecto.NoResultsError, fn ->
        TimeOff.review_request(Scope.for_user(other_manager), request.id, :approved)
      end
    end

    test "employees can't approve requests", ctx do
      request = request_fixture(employee_fixture(ctx.manager))

      assert_raise Ecto.NoResultsError, fn ->
        TimeOff.review_request(ctx.scope, request.id, :approved)
      end
    end
  end

  describe "reopen_request/3" do
    setup ctx, do: %{manager_scope: Scope.for_user(ctx.manager)}

    defp reopen(scope, request), do: TimeOff.reopen_request(scope, request.id, today: today())

    test "undoes an approval: the request is pending again", ctx do
      request = approved_request_fixture(ctx.employee, ctx.manager)

      assert {:ok, reopened} = reopen(ctx.manager_scope, request)
      assert reopened.status == :pending
      assert reopened.reviewed_by_id == nil
      assert reopened.reviewed_at == nil

      # Its days were taken before and still are, now as pending ones.
      assert [%Balance{approved: 0, pending: 5, available: 18} | _] =
               TimeOff.list_balances(ctx.scope, 2027)
    end

    test "undoes a rejection: the days count again and the reason is gone", ctx do
      request = rejected_request_fixture(ctx.employee, ctx.manager)
      assert [%Balance{available: 23} | _] = TimeOff.list_balances(ctx.scope, 2027)

      assert {:ok, %Request{status: :pending, manager_comment: nil}} =
               reopen(ctx.manager_scope, request)

      assert [%Balance{pending: 5, available: 18} | _] = TimeOff.list_balances(ctx.scope, 2027)
    end

    test "the request can be decided again", ctx do
      request = rejected_request_fixture(ctx.employee, ctx.manager)
      {:ok, _} = reopen(ctx.manager_scope, request)

      assert {:ok, %Request{status: :approved, manager_comment: nil}} =
               TimeOff.review_request(ctx.manager_scope, request.id, :approved)
    end

    test "not if the employee asked for some of those days since the rejection", ctx do
      request = rejected_request_fixture(ctx.employee, ctx.manager)
      request_fixture(ctx.employee, start_date: ~D[2027-02-05], end_date: ~D[2027-02-08])

      assert {:error, changeset} = reopen(ctx.manager_scope, request)

      assert "la persona ya tiene otra solicitud del 05/02/2027 al 08/02/2027" in errors_on(
               changeset
             ).start_date

      assert %Request{status: :rejected} = Repo.get!(Request, request.id)
    end

    test "not if the employee has used up the balance since the rejection", ctx do
      june = [start_date: ~D[2027-06-07], end_date: ~D[2027-06-25]]
      july = [start_date: ~D[2027-07-05], end_date: ~D[2027-07-23]]
      request = rejected_request_fixture(ctx.employee, ctx.manager, june)
      request_fixture(ctx.employee, july)

      assert {:error, changeset} = reopen(ctx.manager_scope, request)

      assert "a la persona solo le quedan 8 días de vacaciones en 2027 y esta solicitud ocupa 15" in errors_on(
               changeset
             ).end_date
    end

    test "up to the day the absence starts, not later", ctx do
      request = approved_request_fixture(ctx.employee, ctx.manager)
      first_day = request.start_date

      assert {:error, changeset} =
               TimeOff.reopen_request(ctx.manager_scope, request.id,
                 today: Date.add(first_day, 1)
               )

      assert "la ausencia ya ha empezado" in errors_on(changeset).start_date

      assert {:ok, _} = TimeOff.reopen_request(ctx.manager_scope, request.id, today: first_day)
    end

    test "only a decided request, and only once", ctx do
      request = approved_request_fixture(ctx.employee, ctx.manager)
      {:ok, _} = reopen(ctx.manager_scope, request)

      assert {:error, changeset} = reopen(ctx.manager_scope, request)
      assert "esta decisión ya se había deshecho" in errors_on(changeset).status
    end

    test "neither another manager nor the employee can do it", ctx do
      request = approved_request_fixture(ctx.employee, ctx.manager)

      for scope <- [Scope.for_user(manager_fixture(name: "Otro Responsable")), ctx.scope] do
        assert_raise Ecto.NoResultsError, fn -> reopen(scope, request) end
      end
    end

    test "tells the team and the employee", ctx do
      request = approved_request_fixture(ctx.employee, ctx.manager)
      TimeOff.subscribe_team(ctx.manager_scope)
      TimeOff.subscribe_own_requests(ctx.scope)

      {:ok, _} = reopen(ctx.manager_scope, request)
      assert_receive {:time_off, :reopened, %Request{status: :pending}}
      assert_receive {:time_off, :reopened, %Request{status: :pending}}
    end
  end

  describe "manager lists" do
    test "list_pending_reviews/1 shows only pending requests of direct reports", ctx do
      pending = request_fixture(ctx.employee)
      approved_request_fixture(employee_fixture(ctx.manager), ctx.manager)
      request_fixture(employee_fixture(manager_fixture()))

      assert [%Request{id: id}] = TimeOff.list_pending_reviews(Scope.for_user(ctx.manager))
      assert id == pending.id
    end

    test "list_recent_reviews/1 shows the latest decisions", ctx do
      approved = approved_request_fixture(ctx.employee, ctx.manager)
      request_fixture(ctx.employee, start_date: ~D[2027-03-01], end_date: ~D[2027-03-01])

      assert [%Request{id: id}] = TimeOff.list_recent_reviews(Scope.for_user(ctx.manager))
      assert id == approved.id
    end

    test "team_overlaps/2 lists who else is off on the same days", ctx do
      colleague = employee_fixture(ctx.manager, name: "Bea")

      request =
        request_fixture(ctx.employee, start_date: ~D[2027-02-01], end_date: ~D[2027-02-05])

      overlapping =
        request_fixture(colleague, start_date: ~D[2027-02-05], end_date: ~D[2027-02-09])

      _later = request_fixture(colleague, start_date: ~D[2027-03-01], end_date: ~D[2027-03-01])

      overlaps = TimeOff.team_overlaps(Scope.for_user(ctx.manager), [request])

      assert [%Request{id: id}] = overlaps[request.id]
      assert id == overlapping.id
    end
  end

  describe "list_team_absences/4" do
    setup ctx do
      colleague = employee_fixture(ctx.manager, name: "Bea")
      outsider = employee_fixture(manager_fixture())

      %{
        mine: request_fixture(ctx.employee),
        colleague_request:
          approved_request_fixture(colleague, ctx.manager,
            type: :asuntos_propios,
            start_date: ~D[2027-02-10],
            end_date: ~D[2027-02-10]
          ),
        colleague: colleague,
        outsider_request: request_fixture(outsider)
      }
    end

    test "returns the team's active requests in the period", ctx do
      ids =
        ctx.scope
        |> TimeOff.list_team_absences(~D[2027-02-01], ~D[2027-02-28])
        |> Enum.map(& &1.id)

      assert ids == [ctx.mine.id, ctx.colleague_request.id]
    end

    test "filters by team member and by type", ctx do
      assert [%{id: id}] =
               TimeOff.list_team_absences(ctx.scope, ~D[2027-02-01], ~D[2027-02-28], %{
                 user_id: ctx.colleague.id
               })

      assert id == ctx.colleague_request.id

      assert [%{id: id}] =
               TimeOff.list_team_absences(ctx.scope, ~D[2027-02-01], ~D[2027-02-28], %{
                 type: :vacaciones
               })

      assert id == ctx.mine.id
    end

    test "leaves out requests outside the period", ctx do
      assert [] = TimeOff.list_team_absences(ctx.scope, ~D[2027-04-01], ~D[2027-04-30])
    end
  end

  describe "list_visible_requests/2" do
    test "employees see only their own requests", ctx do
      mine = request_fixture(ctx.employee)
      request_fixture(employee_fixture(ctx.manager))

      assert [%{id: id}] = TimeOff.list_visible_requests(ctx.scope)
      assert id == mine.id
    end

    test "managers see their direct reports' requests, filtered by status and year", ctx do
      pending = request_fixture(ctx.employee)
      approved = approved_request_fixture(employee_fixture(ctx.manager), ctx.manager)
      manager_scope = Scope.for_user(ctx.manager)

      assert length(TimeOff.list_visible_requests(manager_scope)) == 2
      assert [%{id: id}] = TimeOff.list_visible_requests(manager_scope, %{status: :pending})
      assert id == pending.id
      assert [%{id: id}] = TimeOff.list_visible_requests(manager_scope, %{status: :approved})
      assert id == approved.id
      assert [] = TimeOff.list_visible_requests(manager_scope, %{year: 2028})
    end

    test "get_visible_request/2 hides other teams' requests", ctx do
      outsider_request = request_fixture(employee_fixture(manager_fixture()))

      assert TimeOff.get_visible_request(ctx.scope, outsider_request.id) == nil
    end
  end

  describe "live updates" do
    test "the team is notified when a request is created and reviewed", ctx do
      TimeOff.subscribe_team(Scope.for_user(ctx.manager))
      TimeOff.subscribe_own_requests(ctx.scope)

      request = request_fixture(ctx.employee)
      assert_receive {:time_off, :created, %Request{id: id}}
      assert id == request.id

      {:ok, _} = TimeOff.review_request(Scope.for_user(ctx.manager), request.id, :approved)
      # once for the team topic, once for the employee's own topic
      assert_receive {:time_off, :approved, %Request{status: :approved}}
      assert_receive {:time_off, :approved, %Request{status: :approved}}
    end
  end
end
