defmodule GestorAusencias.Accounts.TeamsTest do
  use GestorAusencias.DataCase, async: true

  import GestorAusencias.TimeOffFixtures

  alias GestorAusencias.Accounts
  alias GestorAusencias.Accounts.User

  test "team_id/1 is the manager's id for the manager and their reports" do
    manager = manager_fixture()
    employee = employee_fixture(manager)

    assert Accounts.team_id(manager) == manager.id
    assert Accounts.team_id(employee) == manager.id
  end

  test "an employee without a manager is a team of one" do
    loner = employee_fixture(nil)
    assert Accounts.team_id(loner) == loner.id
    assert [%User{id: id}] = Accounts.list_team(loner)
    assert id == loner.id
  end

  test "list_team/1 returns the manager and their reports, sorted by name" do
    manager = manager_fixture(name: "Carmen")
    ana = employee_fixture(manager, name: "Ana")
    bruno = employee_fixture(manager, name: "Bruno")
    _other_team = employee_fixture(manager_fixture(), name: "Aaron")

    assert Enum.map(Accounts.list_team(ana), & &1.id) == [ana.id, bruno.id, manager.id]
    assert Enum.map(Accounts.list_direct_reports(manager), & &1.id) == [ana.id, bruno.id]
  end

  test "profile_changeset/2 requires a name and a known role" do
    changeset = User.profile_changeset(%User{}, %{name: "", role: "boss"})

    assert %{name: [_], role: [_]} = errors_on(changeset)
  end

  test "manager?/1 and display_name/1" do
    assert User.manager?(%User{role: :manager})
    refute User.manager?(%User{role: :employee})
    assert User.display_name(%User{name: "Ana", email: "ana@example.com"}) == "Ana"
    assert User.display_name(%User{name: nil, email: "ana@example.com"}) == "ana@example.com"
  end
end
