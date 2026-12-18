defmodule GestorAusencias.Demo.DailyResetTest do
  # Not async: the reset process shares this test's database connection.
  use GestorAusencias.DataCase, async: false

  alias GestorAusencias.Accounts.User
  alias GestorAusencias.Demo
  alias GestorAusencias.Demo.DailyReset

  @moduletag :capture_log

  test "creates the demo data when it starts" do
    pid = start_supervised!(DailyReset)
    _ = :sys.get_state(pid)

    assert Repo.get_by(User, email: Demo.manager().email)
  end

  test "checks again on every :check message" do
    pid = start_supervised!(DailyReset)
    _ = :sys.get_state(pid)

    Repo.delete_all(User)
    send(pid, :check)
    _ = :sys.get_state(pid)

    assert Repo.aggregate(User, :count) == 6
  end

  test "tries again soon when a check fails, then waits the full interval" do
    test_pid = self()
    calls = :counters.new(1, [])

    reset = fn ->
      :counters.add(calls, 1, 1)
      call = :counters.get(calls, 1)
      send(test_pid, {:checked, call})
      if call == 1, do: raise("the database is still waking up"), else: :created
    end

    start_supervised!({DailyReset, reset: reset, retry_interval: 10, interval: :timer.hours(1)})

    assert_receive {:checked, 1}
    assert_receive {:checked, 2}, 1_000
    refute_receive {:checked, 3}, 100
  end
end
