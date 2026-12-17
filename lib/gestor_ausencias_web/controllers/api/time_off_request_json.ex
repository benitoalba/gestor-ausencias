defmodule GestorAusenciasWeb.API.TimeOffRequestJSON do
  @moduledoc "JSON representation of time-off requests."

  alias GestorAusencias.Accounts.User
  alias GestorAusencias.TimeOff.{AbsenceType, Request}

  def index(%{requests: requests}), do: %{data: Enum.map(requests, &data/1)}

  def show(%{request: request}), do: %{data: data(request)}

  defp data(%Request{} = request) do
    %{
      id: request.id,
      type: request.type,
      type_label: AbsenceType.label(request.type),
      start_date: request.start_date,
      end_date: request.end_date,
      working_days: request.working_days,
      status: request.status,
      employee: %{id: request.user.id, name: User.display_name(request.user)},
      employee_comment: request.employee_comment,
      manager_comment: request.manager_comment,
      reviewed_at: request.reviewed_at,
      requested_at: request.inserted_at
    }
  end
end
