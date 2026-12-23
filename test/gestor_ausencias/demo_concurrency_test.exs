defmodule GestorAusencias.DemoConcurrencyTest do
  @moduledoc """
  Two copies of the app resetting the same demo database at the same moment, on
  real database connections (see `GestorAusencias.TimeOffConcurrencyTest`).
  """
  use ExUnit.Case, async: false

  alias Ecto.Adapters.SQL.Sandbox
  alias GestorAusencias.{Demo, Repo}
  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.Request

  @rounds 5

  setup do
    delete_all = fn ->
      Sandbox.unboxed_run(Repo, fn ->
        # Deleting a user deletes their requests and tokens too.
        Repo.delete_all(User)
      end)
    end

    delete_all.()
    on_exit(delete_all)
  end

  defp unboxed(fun), do: Sandbox.unboxed_run(Repo, fun)

  defp reset_twice_at_once do
    [&Demo.reset_if_stale!/0, &Demo.reset_if_stale!/0]
    |> Enum.map(fn reset -> Task.async(fn -> unboxed(reset) end) end)
    |> Task.await_many()
    |> Enum.sort()
  end

  defp assert_one_team do
    unboxed(fn ->
      assert Repo.aggregate(User, :count) == 6
      assert Repo.aggregate(Request, :count) == 8
    end)
  end

  test "only one of them creates the demo team" do
    for _ <- 1..@rounds do
      unboxed(fn -> Repo.delete_all(User) end)

      assert reset_twice_at_once() == [:created, :fresh]
      assert_one_team()
    end
  end

  test "only one of them resets the data of another day" do
    unboxed(&Demo.seed/0)

    for _ <- 1..@rounds do
      yesterday = DateTime.utc_now(:second) |> DateTime.add(-1, :day)
      unboxed(fn -> Repo.update_all(User, set: [inserted_at: yesterday]) end)

      assert reset_twice_at_once() == [:fresh, :reset]
      assert_one_team()
    end
  end
end
