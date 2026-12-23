defmodule GestorAusencias.TimeOffFixtures do
  @moduledoc """
  Test helpers for teams and time-off requests.

  Domain tests freeze "today" at `today/0` and use 2027 dates, so they
  don't depend on the real date or on the holidays configured for other years.
  """

  import GestorAusencias.AccountsFixtures

  alias GestorAusencias.{Accounts, TimeOff}
  alias GestorAusencias.Accounts.Scope

  @today ~D[2027-01-04]

  @doc "The frozen 'today' used by domain tests (Monday 4 January 2027)."
  def today, do: @today

  def manager_fixture(attrs \\ %{}) do
    profile_fixture(Map.merge(%{name: "Laura Gómez", role: :manager}, Map.new(attrs)))
  end

  def employee_fixture(manager, attrs \\ %{}) do
    defaults = %{
      name: "Empleado #{System.unique_integer([:positive])}",
      role: :employee,
      manager_id: manager && manager.id
    }

    profile_fixture(Map.merge(defaults, Map.new(attrs)))
  end

  defp profile_fixture(attrs) do
    {:ok, user} = Accounts.update_user_profile(user_fixture(), attrs)
    user
  end

  @doc """
  Creates a pending request through the context, so every validation runs.
  Defaults to a week of vacation, Monday 1 to Friday 5 February 2027.
  """
  def request_fixture(user, attrs \\ %{}) do
    attrs =
      Enum.into(attrs, %{
        type: :vacaciones,
        start_date: ~D[2027-02-01],
        end_date: ~D[2027-02-05]
      })

    # Tests of a page that uses the real date may ask for days before the frozen one.
    today = Enum.min([@today, attrs.start_date], Date)

    {:ok, request} = TimeOff.create_request(Scope.for_user(user), attrs, today: today)
    request
  end

  @doc "Creates a request and approves it as `manager`."
  def approved_request_fixture(user, manager, attrs \\ %{}) do
    request = request_fixture(user, attrs)

    {:ok, request} =
      TimeOff.review_request(Scope.for_user(manager), request.id, :approved)

    request
  end

  @doc "Creates a request and rejects it as `manager`."
  def rejected_request_fixture(user, manager, attrs \\ %{}) do
    request = request_fixture(user, attrs)

    {:ok, request} =
      TimeOff.review_request(Scope.for_user(manager), request.id, :rejected, %{
        manager_comment: "Coincide con la entrega"
      })

    request
  end
end
