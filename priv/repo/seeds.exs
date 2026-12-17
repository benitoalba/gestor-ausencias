# Demo data: one manager, five employees and a few requests in every state.
#
#     mix run priv/repo/seeds.exs      (also runs as part of `mix ecto.setup`)
#
# Accounts and password are listed in GestorAusencias.Demo. Dates are relative
# to today, so the demo always has recent and upcoming absences.

alias GestorAusencias.{Accounts, Demo, Repo, TimeOff}
alias GestorAusencias.Accounts.{Scope, User}
alias GestorAusencias.TimeOff.WorkingDays

defmodule Seeds do
  @doc "Creates a confirmed user with the demo password."
  def user!(%{name: name, email: email, role: role}, manager_id) do
    {:ok, user} = Accounts.register_user(%{email: email})

    {:ok, user} =
      Accounts.update_user_profile(user, %{name: name, role: role, manager_id: manager_id})

    {:ok, {user, _expired_tokens}} =
      Accounts.update_user_password(user, %{password: Demo.password()})

    user |> User.confirm_changeset() |> Repo.update!()
  end

  @doc """
  Start and end of a request of `days` working days starting on the first
  working day `offset` days from today. Never crosses into the next year.
  """
  def span(today, offset, days) do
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

  @doc "Creates a request as if it had been made 45 days ago, then reviews it."
  def request!(user, type, {first, last}, review \\ nil, manager \\ nil, comment \\ nil) do
    attrs = %{type: type, start_date: first, end_date: last}
    as_of = Date.add(Date.utc_today(), -45)

    case TimeOff.create_request(Scope.for_user(user), attrs, today: as_of) do
      {:ok, request} when review in [:approved, :rejected] ->
        {:ok, _} =
          TimeOff.review_request(Scope.for_user(manager), request.id, review, %{
            "manager_comment" => comment
          })

      {:ok, _request} ->
        :ok

      {:error, changeset} ->
        IO.puts("Skipped a demo request for #{user.name}: #{inspect(changeset.errors)}")
    end
  end
end

if Repo.get_by(User, email: Demo.manager().email) do
  IO.puts("Demo data already exists. Run `mix ecto.reset` to start from scratch.")
else
  today = Date.utc_today()

  manager = Seeds.user!(Demo.manager(), nil)

  [ana, carlos, lucia, javier, marta] =
    Enum.map(Demo.employees(), &Seeds.user!(&1, manager.id))

  Seeds.request!(
    ana,
    :vacaciones,
    Seeds.span(today, -14, 5),
    :approved,
    manager,
    "¡Que lo disfrutes!"
  )

  Seeds.request!(carlos, :asuntos_propios, Seeds.span(today, -7, 1), :approved, manager)
  Seeds.request!(lucia, :vacaciones, Seeds.span(today, 3, 4), :approved, manager)
  Seeds.request!(marta, :asuntos_propios, Seeds.span(today, 5, 1), :approved, manager)
  # Two pending requests on overlapping days: the manager gets a warning.
  Seeds.request!(carlos, :vacaciones, Seeds.span(today, 10, 5))
  Seeds.request!(javier, :vacaciones, Seeds.span(today, 12, 3))

  Seeds.request!(
    ana,
    :vacaciones,
    Seeds.span(today, 20, 2),
    :rejected,
    manager,
    "Coincide con la entrega del proyecto. ¿Puedes moverlo una semana?"
  )

  IO.puts("""
  Demo data created. Log in at http://localhost:4000 with password #{Demo.password()}:
    #{Demo.manager().email} (responsable)
    #{Enum.map_join(Demo.employees(), ", ", & &1.email)}
  """)
end
