# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.EventServer do
  @moduledoc "Serializes mutations for a single event and holds its committed snapshot."

  use GenServer, restart: :transient

  alias Orchestr.Clock
  alias Orchestr.Crew.Grant
  alias Orchestr.Crew.View, as: CrewView
  alias Orchestr.Events
  alias Orchestr.Events.{Access, Commands, EventSupervisor, Policy, View}
  alias Orchestr.Events.Registry, as: EventRegistry

  @doc false
  def start_link({event_id, _callers, _starts} = args) do
    GenServer.start_link(__MODULE__, args, name: {:via, Registry, {EventRegistry, event_id}})
  end

  @doc false
  def run(event_id, actor, command, opts), do: call(event_id, {:run, actor, command, opts})

  @doc false
  def view(event_id, actor), do: call(event_id, {:view, actor})

  @doc false
  def settings(event_id, actor), do: call(event_id, {:settings, actor})

  @impl true
  def init({event_id, callers, starts}) do
    Process.put(:"$callers", callers)

    case with_database(fn -> Commands.load(event_id) end) do
      {:ok, snapshot} ->
        restarted? = :atomics.exchange(starts, 1, 1) == 1
        {:ok, snapshot, {:continue, restarted?}}

      {:error, reason} ->
        {:stop, reason}
    end
  end

  @impl true
  def handle_continue(restarted?, snapshot) do
    if restarted?, do: broadcast(snapshot.event, :recovered)
    {:noreply, snapshot, idle_timeout(snapshot)}
  end

  @impl true
  def handle_call({:view, %Grant{} = grant}, _from, snapshot) do
    {:reply, CrewView.build(snapshot, grant, Clock.now()), snapshot, idle_timeout(snapshot)}
  end

  def handle_call({:view, identity}, _from, snapshot) do
    actor = Access.actor(identity, snapshot.event, snapshot.access.members)

    reply =
      if Policy.can?(actor, :view, snapshot.event) do
        {:ok, View.build(snapshot, Clock.now(), actor)}
      else
        {:error, :forbidden}
      end

    {:reply, reply, snapshot, idle_timeout(snapshot)}
  end

  def handle_call({:settings, identity}, _from, snapshot) do
    actor = Access.actor(identity, snapshot.event, snapshot.access.members)

    reply =
      if Policy.can?(actor, :manage_members, snapshot.event) do
        {:ok, Access.settings(snapshot, Clock.now())}
      else
        {:error, :forbidden}
      end

    {:reply, reply, snapshot, idle_timeout(snapshot)}
  end

  def handle_call({:run, actor, command, opts, callers}, _from, snapshot) do
    Process.put(:"$callers", callers)

    case with_database(fn -> Commands.commit(snapshot.event.id, actor, command, opts) end) do
      {:ok, {:deleted, event, links}} ->
        Registry.unregister(EventRegistry, event.id)
        broadcast(event, :deleted)
        revoke_links(links)
        {:stop, :normal, {:ok, :deleted}, snapshot}

      {:ok, {committed, result, revoked}} ->
        event = committed.event

        :telemetry.execute([:orchestr, :event_server, :committed], %{rev: event.rev}, %{
          event_id: event.id
        })

        broadcast(event, command_kind(command))

        revoke_links(revoked)

        {:reply, {:ok, result}, committed, idle_timeout(committed)}

      {:error, _reason} = error ->
        {:reply, error, snapshot, idle_timeout(snapshot)}
    end
  end

  @impl true
  def handle_info(:timeout, snapshot) do
    Registry.unregister(EventRegistry, snapshot.event.id)
    {:stop, :normal, snapshot}
  end

  defp call(event_id, request) do
    callers = [self() | Process.get(:"$callers", [])]

    with {:ok, id} <- Ecto.UUID.cast(event_id),
         {:ok, pid} <- EventSupervisor.ensure_started(id, callers) do
      GenServer.call(pid, with_callers(request, callers), 10_000)
    else
      :error -> {:error, :not_found}
      {:error, :not_found} = error -> error
      {:error, _reason} -> {:error, :unavailable}
    end
  catch
    :exit, _reason -> {:error, :unavailable}
  end

  defp with_callers({:run, actor, command, opts}, callers),
    do: {:run, actor, command, opts, callers}

  defp with_callers(request, _callers), do: request

  defp with_database(operation) do
    operation.()
  rescue
    _error in DBConnection.ConnectionError ->
      {:error, :unavailable}

    error in Postgrex.Error ->
      case error.postgres do
        %{code: code} when code in [:admin_shutdown, :crash_shutdown, :cannot_connect_now] ->
          {:error, :unavailable}

        _ ->
          reraise error, __STACKTRACE__
      end
  end

  defp revoke_links(ids) do
    Enum.each(ids, &Phoenix.PubSub.broadcast(Orchestr.PubSub, Events.crew_topic(&1), :revoked))
  end

  defp broadcast(event, kind) do
    Phoenix.PubSub.broadcast(
      Orchestr.PubSub,
      Events.topic(event.id),
      {:event_changed, %{event_id: event.id, rev: event.rev, kind: kind}}
    )
  end

  defp command_kind(command) when is_tuple(command), do: elem(command, 0)
  defp command_kind(command), do: command

  defp idle_timeout(%{event: %{status: :live}}),
    do: Application.fetch_env!(:orchestr, :live_event_idle_timeout_ms)

  defp idle_timeout(_snapshot), do: Application.fetch_env!(:orchestr, :event_idle_timeout_ms)
end
