# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.EventCommitTest do
  use ExUnit.Case, async: false

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Ecto.Adapters.SQL.Sandbox
  alias Orchestr.Events
  alias Orchestr.Events.Event
  alias Orchestr.Events.Registry, as: EventRegistry
  alias Orchestr.Repo

  test "the change is invisible until the commit and published with metadata only" do
    Sandbox.unboxed_run(Repo, fn ->
      owner = user_fixture()
      event = event_fixture(owner)

      try do
        commit_assertions(event, owner)
      after
        Repo.delete!(event)
        Repo.delete!(owner)
      end
    end)
  end

  defp commit_assertions(event, owner) do
    assert {:ok, _view} = Events.view(event.id, owner)
    [{pid, _}] = Registry.lookup(EventRegistry, event.id)
    Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.topic(event.id))
    handler = make_ref()

    :telemetry.attach(
      handler,
      [:orchestr, :repo, :query],
      &__MODULE__.hold_event_update/4,
      {self(), pid}
    )

    try do
      task =
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            Events.run(
              event.id,
              owner,
              {:add_item, %{title: "Committed", planned_duration_seconds: 60}}
            )
          end)
        end)

      assert_receive {:waiting_to_commit, ^pid}, 1000
      assert Repo.get!(Event, event.id).rev == 0
      refute_receive {:event_changed, _}
      send(pid, :allow_commit)

      id = event.id
      assert_receive {:event_changed, change}, 1000
      assert change == %{event_id: id, rev: 1, kind: :add_item}
      assert Repo.get!(Event, id).rev == 1
      assert {:ok, 1} = Task.await(task)
    after
      :telemetry.detach(handler)
    end
  end

  @doc false
  def hold_event_update(
        _event,
        _measurements,
        %{source: "events", query: "UPDATE " <> _},
        {test, pid}
      )
      when self() == pid do
    send(test, {:waiting_to_commit, pid})

    receive do
      :allow_commit -> :ok
    after
      3000 -> :ok
    end
  end

  def hold_event_update(_event, _measurements, _metadata, _data), do: :ok
end
