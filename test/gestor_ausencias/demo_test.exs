defmodule GestorAusencias.DemoTest do
  use GestorAusencias.DataCase, async: true

  import GestorAusencias.AccountsFixtures

  alias GestorAusencias.{Accounts, Demo, TimeOff}
  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.{Request, WorkingDays}

  defp count(queryable), do: Repo.aggregate(queryable, :count)
  defp manager, do: Repo.get_by!(User, email: Demo.manager().email)

  defp statuses do
    from(r in Request, select: r.status) |> Repo.all() |> Enum.frequencies()
  end

  describe "seed/1" do
    test "creates the team and requests in every state, once" do
      assert Demo.seed() == :created

      assert count(User) == 6
      assert from(u in User, where: u.manager_id == ^manager().id) |> count() == 5
      assert statuses() == %{approved: 5, pending: 2, rejected: 1}

      assert Demo.seed() == :exists
      assert count(User) == 6
    end

    test "someone is away today and two pending requests overlap, also around New Year" do
      for today <- Date.range(~D[2026-12-14], ~D[2027-01-15]) do
        Demo.reset!(today)
        scope = Accounts.Scope.for_user(manager())

        assert statuses() == %{approved: 5, pending: 2, rejected: 1}, "on #{today}"

        assert [carlos, javier] = TimeOff.list_pending_reviews(scope)
        assert Request.overlaps?(carlos, javier), "on #{today}"

        # 31 December is the exception: four days don't fit before the year ends.
        if WorkingDays.working_day?(today) and today != ~D[2026-12-31] do
          assert scope
                 |> TimeOff.list_team_absences(today, today)
                 |> Enum.any?(&(&1.status == :approved)),
                 "on #{today}"
        end
      end
    end

    test "every account logs in with the demo password" do
      Demo.seed()

      for account <- Demo.accounts() do
        user = Accounts.get_user_by_email_and_password(account.email, Demo.password())

        assert %User{name: name, role: role, confirmed_at: %DateTime{}} = user
        assert {name, role} == {account.name, account.role}
      end
    end
  end

  describe "reset_if_stale!/1" do
    test "creates the team when there is none" do
      assert Demo.reset_if_stale!() == :created
      assert count(User) == 6
    end

    test "leaves data created today alone" do
      Demo.seed()
      %User{id: manager_id} = manager()
      Repo.delete_all(from r in Request, where: r.status == :pending)

      assert Demo.reset_if_stale!() == :fresh
      assert manager().id == manager_id
      assert statuses()[:pending] == nil
    end

    test "starts over on a later day, removing every other change" do
      Demo.seed()
      %User{id: old_manager_id} = manager()
      visitor = user_fixture()
      Repo.delete_all(from r in Request, where: r.status == :pending)

      assert Demo.reset_if_stale!(Date.add(GestorAusencias.LocalDate.today(), 1)) == :reset

      refute manager().id == old_manager_id
      refute Repo.get(User, visitor.id)
      assert count(User) == 6
      assert statuses() == %{approved: 5, pending: 2, rejected: 1}
    end

    test "disconnects the pages of the accounts it deletes" do
      Demo.seed()
      token = Accounts.generate_user_session_token(manager())
      GestorAusenciasWeb.Endpoint.subscribe("users_sessions:#{Base.url_encode64(token)}")

      Demo.reset!()

      assert_receive %Phoenix.Socket.Broadcast{event: "disconnect"}
    end
  end
end
