defmodule GestorAusencias.Demo.DailyReset do
  @moduledoc """
  In the public demo, puts the demo data back to its starting point once a day.

  It checks when the app starts and then every hour. Online, the app stops
  when nobody is using it, so the check at start-up covers most days.
  A failed check (for example, the database is still waking up) is logged
  and tried again on the next one.
  """

  use GenServer

  require Logger

  alias GestorAusencias.Demo

  @default_interval :timer.hours(1)

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @impl true
  def init(opts) do
    {:ok, %{interval: Keyword.get(opts, :interval, @default_interval)}, {:continue, :check}}
  end

  @impl true
  def handle_continue(:check, state), do: {:noreply, check(state)}

  @impl true
  def handle_info(:check, state), do: {:noreply, check(state)}

  defp check(state) do
    case Demo.reset_if_stale!() do
      :fresh -> :ok
      result -> Logger.info("Demo data #{result} for #{Date.utc_today()}")
    end

    schedule(state)
  rescue
    error ->
      Logger.error("Demo reset failed: " <> Exception.message(error))
      schedule(state)
  end

  defp schedule(state) do
    Process.send_after(self(), :check, state.interval)
    state
  end
end
