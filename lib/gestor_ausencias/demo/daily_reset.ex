defmodule GestorAusencias.Demo.DailyReset do
  @moduledoc """
  In the public demo, puts the demo data back to its starting point once a day.

  It checks when the app starts and then every hour. Online, the app stops
  when nobody is using it, so the check at start-up covers most days.

  Right after the server starts, the database connections can take a few
  seconds to open. A failed check is logged and tried again 15 seconds later.
  """

  use GenServer

  require Logger

  alias GestorAusencias.{Demo, LocalDate}

  @default_interval :timer.hours(1)
  @default_retry_interval :timer.seconds(15)

  @doc """
  Options: `:interval` and `:retry_interval` in milliseconds, `:reset` (the
  function that does the check, `Demo.reset_if_stale!/0` by default) and `:name`.
  """
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @impl true
  def init(opts) do
    state = %{
      interval: Keyword.get(opts, :interval, @default_interval),
      retry_interval: Keyword.get(opts, :retry_interval, @default_retry_interval),
      reset: Keyword.get(opts, :reset, &Demo.reset_if_stale!/0)
    }

    {:ok, state, {:continue, :check}}
  end

  @impl true
  def handle_continue(:check, state), do: {:noreply, check(state)}

  @impl true
  def handle_info(:check, state), do: {:noreply, check(state)}

  defp check(state) do
    case state.reset.() do
      :fresh -> :ok
      result -> Logger.info("Demo data #{result} for #{LocalDate.today()}")
    end

    schedule(state, state.interval)
  rescue
    error -> retry(state, Exception.message(error))
  catch
    :exit, reason -> retry(state, inspect(reason))
  end

  defp retry(state, reason) do
    Logger.warning(
      "Demo reset failed, trying again in #{div(state.retry_interval, 1000)} s: " <> reason
    )

    schedule(state, state.retry_interval)
  end

  defp schedule(state, after_ms) do
    Process.send_after(self(), :check, after_ms)
    state
  end
end
