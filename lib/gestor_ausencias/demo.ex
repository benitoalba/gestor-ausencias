defmodule GestorAusencias.Demo do
  @moduledoc """
  The demo team: a manager, five employees and a few requests in every state.

  `priv/repo/seeds.exs` creates it in development. In the public demo,
  `GestorAusencias.Demo.DailyReset` creates it again every day, so visitors
  always start from the same data and the dates stay current.

  Two settings control the demo:

    * `:demo_accounts` - list the accounts on the login page, each with a
      one-click login button (`config/dev.exs`, and the public demo).
    * `:public_demo` - the app is online for anyone to try: the accounts'
      email and password can't be changed, there is no magic-link login and
      the data is reset daily. Set by `DEMO_MODE=true` (`config/runtime.exs`).

  The names are fictional and the emails use the reserved example.com domain.
  """

  require Logger

  alias GestorAusencias.{Accounts, Repo, TimeOff}
  alias GestorAusencias.Accounts.{Scope, User, UserToken}
  alias GestorAusencias.TimeOff.{Request, WorkingDays}

  @password "vacaciones2027"

  @manager %{name: "Laura Gómez", email: "laura@example.com", role: :manager}

  @employees [
    %{name: "Ana Ruiz", email: "ana@example.com"},
    %{name: "Carlos Martín", email: "carlos@example.com"},
    %{name: "Lucía Fernández", email: "lucia@example.com"},
    %{name: "Javier Sánchez", email: "javier@example.com"},
    %{name: "Marta López", email: "marta@example.com"}
  ]

  def password, do: @password
  def manager, do: @manager
  def employees, do: Enum.map(@employees, &Map.put(&1, :role, :employee))
  def accounts, do: [manager() | employees()]

  @doc "True when the login page should list the demo accounts."
  def enabled?, do: Application.get_env(:gestor_ausencias, :demo_accounts, false)

  @doc "True when the app runs as a public demo (see the module docs)."
  def public?, do: Application.get_env(:gestor_ausencias, :public_demo, false)

  @doc """
  Creates the demo team unless it already exists. Dates are relative to `today`.

  Returns `:created` or `:exists`.
  """
  def seed(today \\ Date.utc_today()) do
    if Repo.get_by(User, email: @manager.email) do
      :exists
    else
      create_team!(today)
      :created
    end
  end

  @doc """
  Deletes every user and request, then creates the demo team again.

  Only for the demo database: it removes all data.
  """
  def reset!(today \\ Date.utc_today()) do
    {:ok, :created} =
      Repo.transact(fn ->
        Repo.delete_all(Request)
        Repo.delete_all(UserToken)
        Repo.delete_all(User)
        create_team!(today)
        {:ok, :created}
      end)

    :ok
  end

  @doc """
  Resets the demo if it was created before `today`, or creates it if missing.

  Returns `:fresh` (nothing to do), `:reset` or `:created`.
  """
  def reset_if_stale!(today \\ Date.utc_today()) do
    case Repo.get_by(User, email: @manager.email) do
      nil ->
        reset!(today)
        :created

      %User{inserted_at: created_at} ->
        if Date.before?(DateTime.to_date(created_at), today) do
          reset!(today)
          :reset
        else
          :fresh
        end
    end
  end

  defp create_team!(today) do
    manager = user!(@manager, nil)
    [ana, carlos, lucia, javier, marta] = Enum.map(employees(), &user!(&1, manager.id))

    request!(ana, :vacaciones, span(today, -14, 5), today, {:approved, manager},
      comment: "¡Que lo disfrutes!"
    )

    request!(carlos, :asuntos_propios, span(today, -7, 1), today, {:approved, manager})
    request!(lucia, :vacaciones, span(today, 3, 4), today, {:approved, manager})
    request!(marta, :asuntos_propios, span(today, 5, 1), today, {:approved, manager})

    # Two pending requests on overlapping days: the manager sees a warning.
    request!(carlos, :vacaciones, span(today, 10, 5), today)
    request!(javier, :vacaciones, span(today, 12, 3), today)

    request!(ana, :vacaciones, span(today, 20, 2), today, {:rejected, manager},
      comment: "Coincide con la entrega del proyecto. ¿Puedes moverlo una semana?"
    )
  end

  # A confirmed user with the demo password.
  defp user!(%{name: name, email: email, role: role}, manager_id) do
    {:ok, user} = Accounts.register_user(%{email: email})

    {:ok, user} =
      Accounts.update_user_profile(user, %{name: name, role: role, manager_id: manager_id})

    {:ok, {user, _expired_tokens}} = Accounts.update_user_password(user, %{password: @password})

    user |> User.confirm_changeset() |> Repo.update!()
  end

  # First and last day of a request of `days` working days, starting on the
  # first working day `offset` days from today. Never crosses into next year.
  defp span(today, offset, days) do
    first = WorkingDays.next_working_day(Date.add(today, offset))
    {first, walk(first, first, days - 1)}
  end

  defp walk(_first, last, 0), do: last

  defp walk(first, last, remaining) do
    next = Date.add(last, 1)

    cond do
      next.year != first.year -> last
      WorkingDays.working_day?(next) -> walk(first, next, remaining - 1)
      true -> walk(first, next, remaining)
    end
  end

  # Creates the request as if it was made 45 days ago, then reviews it.
  defp request!(user, type, {first, last}, today, review \\ nil, opts \\ []) do
    attrs = %{type: type, start_date: first, end_date: last}
    made_on = Date.add(today, -45)

    case {TimeOff.create_request(Scope.for_user(user), attrs, today: made_on), review} do
      {{:ok, request}, {decision, manager}} ->
        {:ok, _} =
          TimeOff.review_request(Scope.for_user(manager), request.id, decision, %{
            "manager_comment" => opts[:comment]
          })

      {{:ok, _request}, nil} ->
        :ok

      {{:error, changeset}, _review} ->
        Logger.warning("Skipped a demo request for #{user.name}: #{inspect(changeset.errors)}")
    end
  end
end
