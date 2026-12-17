defmodule GestorAusencias.TimeOff.BalanceTest do
  use ExUnit.Case, async: true

  alias GestorAusencias.TimeOff.Balance

  defp request(type, status, start_date, days) do
    %{type: type, status: status, start_date: start_date, working_days: days}
  end

  test "with no requests, everything is available" do
    balance = Balance.compute(:vacaciones, 2027, [])

    assert %Balance{allowance: 23, approved: 0, pending: 0, available: 23} = balance
  end

  test "approved and pending days both reduce what is available" do
    requests = [
      request(:vacaciones, :approved, ~D[2027-02-01], 5),
      request(:vacaciones, :pending, ~D[2027-07-05], 3)
    ]

    assert %Balance{approved: 5, pending: 3, available: 15} =
             Balance.compute(:vacaciones, 2027, requests)
  end

  test "ignores other types, other years, and rejected or cancelled requests" do
    requests = [
      request(:asuntos_propios, :approved, ~D[2027-02-01], 1),
      request(:vacaciones, :approved, ~D[2026-12-28], 4),
      request(:vacaciones, :rejected, ~D[2027-03-01], 5),
      request(:vacaciones, :cancelled, ~D[2027-04-05], 2)
    ]

    assert %Balance{available: 23} = Balance.compute(:vacaciones, 2027, requests)
  end

  test "each type has its own allowance" do
    assert %Balance{allowance: 2} = Balance.compute(:asuntos_propios, 2027, [])
  end
end
