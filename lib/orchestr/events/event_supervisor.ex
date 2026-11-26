# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.EventSupervisor do
  @moduledoc "Starts one supervised event server per event ID."

  use DynamicSupervisor

  alias Orchestr.Events.EventServer
  alias Orchestr.Events.Registry, as: EventRegistry

  @doc false
  def start_link(opts), do: DynamicSupervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts) do
    # The restart budget is shared by unrelated events.
    DynamicSupervisor.init(strategy: :one_for_one, max_restarts: 12, max_seconds: 5)
  end

  @doc "Returns the registered server or lazily starts it."
  @spec ensure_started(Ecto.UUID.t(), [pid()]) :: {:ok, pid()} | {:error, term()}
  def ensure_started(event_id, callers) do
    case GenServer.whereis({:via, Registry, {EventRegistry, event_id}}) do
      nil ->
        args = {event_id, callers, :atomics.new(1, [])}

        case DynamicSupervisor.start_child(__MODULE__, {EventServer, args}) do
          {:error, {:already_started, pid}} -> {:ok, pid}
          result -> result
        end

      pid ->
        {:ok, pid}
    end
  end
end
