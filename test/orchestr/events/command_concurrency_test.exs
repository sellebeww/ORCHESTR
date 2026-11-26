# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.CommandConcurrencyTest do
  use ExUnit.Case, async: false

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Ecto.Adapters.SQL.Sandbox
  alias Orchestr.Events
  alias Orchestr.Repo

  @tag :event_race
  test "separate transactions racing from the same revision commit at most one mutation" do
    Sandbox.unboxed_run(Repo, fn ->
      owner = user_fixture()
      event = event_fixture(owner)

      try do
        parent = self()

        tasks =
          for title <- ["First", "Second"] do
            command = {:add_item, %{title: title, planned_duration_seconds: 10}}

            Task.async(fn ->
              Sandbox.unboxed_run(Repo, fn ->
                send(parent, {:ready, self()})

                receive do
                  :start ->
                    Events.run(event.id, owner, command, expected_rev: 0)
                after
                  5000 -> flunk("did not receive the start signal")
                end
              end)
            end)
          end

        for _task <- tasks do
          assert_receive {:ready, pid}, 5000
          assert pid in Enum.map(tasks, & &1.pid)
        end

        Enum.each(tasks, &send(&1.pid, :start))
        answers = Task.await_many(tasks)
        assert Enum.sort(answers) == [{:error, :stale}, {:ok, 1}]
        assert %{rev: 1, items: [%{position: 1}]} = Events.get_event_for!(owner, event.id)
      after
        Repo.delete!(event)
        Repo.delete!(owner)
      end
    end)
  end

  @tag capture_log: true
  test "rolls back an inserted item if updating the event revision fails" do
    Sandbox.checkout(Repo)
    owner = user_fixture()
    event = event_fixture(owner)
    Repo.update!(Ecto.Changeset.change(event, rev: 2_147_483_647))

    Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.topic(event.id))

    assert {:error, :unavailable} =
             Events.run(
               event.id,
               owner,
               {:add_item, %{title: "Rollback", planned_duration_seconds: 10}}
             )

    assert_receive {:event_changed, %{kind: :recovered, rev: 2_147_483_647}}, 1000
    assert %{rev: 2_147_483_647, items: []} = Events.get_event_for!(owner, event.id)
  end
end
