defmodule GestorAusencias.TimeOffConcurrencyTest do
  @moduledoc """
  Two actions at the same moment, on real database connections.

  The sandbox shares one connection between the test's processes, which would
  hide the races, so these tests leave it and delete what they create.
  """
  use ExUnit.Case, async: false

  import GestorAusencias.TimeOffFixtures

  alias Ecto.Adapters.SQL.Sandbox
  alias GestorAusencias.{Repo, TimeOff}
  alias GestorAusencias.Accounts.Scope

  @rounds 10

  defp with_team(fun) do
    Sandbox.unboxed_run(Repo, fn ->
      manager = manager_fixture()
      employee = employee_fixture(manager)

      try do
        fun.(Scope.for_user(manager), Scope.for_user(employee))
      after
        # Deleting a user deletes their requests and tokens too.
        Repo.delete!(employee)
        Repo.delete!(manager)
      end
    end)
  end

  # Runs the functions at once and returns how many of them succeeded.
  defp successes(funs) do
    funs
    |> Enum.map(fn fun -> Task.async(fn -> Sandbox.unboxed_run(Repo, fun) end) end)
    |> Task.await_many()
    |> Enum.count(&match?({:ok, _}, &1))
  end

  test "only one of two decisions on the same request counts" do
    with_team(fn manager, employee ->
      for _ <- 1..@rounds do
        request = request_fixture(employee.user)

        assert 1 ==
                 successes([
                   fn -> TimeOff.review_request(manager, request.id, :approved) end,
                   fn ->
                     TimeOff.review_request(manager, request.id, :rejected, %{
                       manager_comment: "No"
                     })
                   end
                 ])

        Repo.delete!(request)
      end
    end)
  end

  test "a request can't be approved and cancelled at once" do
    with_team(fn manager, employee ->
      for _ <- 1..@rounds do
        request = request_fixture(employee.user)

        assert 1 ==
                 successes([
                   fn -> TimeOff.review_request(manager, request.id, :approved) end,
                   fn -> TimeOff.cancel_request(employee, request.id) end
                 ])

        Repo.delete!(request)
      end
    end)
  end

  test "two requests at once can't add up to more than the balance" do
    create = fn scope, first, last ->
      attrs = %{type: :vacaciones, start_date: first, end_date: last}
      fn -> TimeOff.create_request(scope, attrs, today: today()) end
    end

    with_team(fn _manager, employee ->
      for _ <- 1..@rounds do
        # 15 working days each, out of 23.
        assert 1 ==
                 successes([
                   create.(employee, ~D[2027-06-07], ~D[2027-06-25]),
                   create.(employee, ~D[2027-07-05], ~D[2027-07-23])
                 ])

        Enum.each(TimeOff.list_own_requests(employee), &Repo.delete!/1)
      end
    end)
  end

  test "undoing a rejection and asking for other days can't exceed the balance either" do
    with_team(fn manager, employee ->
      for _ <- 1..@rounds do
        june = [start_date: ~D[2027-06-07], end_date: ~D[2027-06-25]]
        july = %{type: :vacaciones, start_date: ~D[2027-07-05], end_date: ~D[2027-07-23]}
        rejected = rejected_request_fixture(employee.user, manager.user, june)

        # 15 working days each, out of 23.
        assert 1 ==
                 successes([
                   fn -> TimeOff.reopen_request(manager, rejected.id, today: today()) end,
                   fn -> TimeOff.create_request(employee, july, today: today()) end
                 ])

        Enum.each(TimeOff.list_own_requests(employee), &Repo.delete!/1)
      end
    end)
  end
end
