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
end
