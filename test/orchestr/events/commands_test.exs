# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.CommandsTest do
  use Orchestr.DataCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Events
  alias Orchestr.Events.{Actor, Commands, RunLog}

  setup do
    owner = user_fixture()
    %{owner: owner, event: event_fixture(owner)}
  end

  test "adds, edits, reorders and deletes with one revision per accepted command", %{
    owner: owner,
    event: event
  } do
    assert {:ok, 1} =
             Events.run(event.id, owner, {:add_item, %{title: "A", planned_duration_seconds: 60}})

    second = add_item_fixture(owner, event, %{title: "B"})
    third = add_item_fixture(owner, event, %{title: "C"})
    [first | _] = Events.get_event_for!(owner, event.id).items

    assert {:ok, 4} = Events.run(event.id, owner, {:update_item, first.id, %{title: "A1"}})

    assert {:ok, 5} =
             Events.run(event.id, owner, {:reorder, [third.id, first.id, second.id]},
               expected_rev: 4
             )

    assert {:ok, 6} = Events.run(event.id, owner, {:delete_item, first.id}, expected_rev: 5)

    current = Events.get_event_for!(owner, event.id)
    assert current.rev == 6
    assert Enum.map(current.items, &{&1.title, &1.position}) == [{"C", 1}, {"B", 2}]
    assert Repo.aggregate(RunLog, :count) == 0
  end

  test "rejects stale, invalid, incomplete and unauthorized commands without changing state", %{
    owner: owner,
    event: event
  } do
    item = add_item_fixture(owner, event)
    stranger = user_fixture()
    before_event = Events.get_event_for!(owner, event.id)

    assert {:error, :forbidden} = Events.run(event.id, stranger, {:delete_item, item.id})

    assert {:error, :stale} =
             Events.run(event.id, owner, {:delete_item, item.id}, expected_rev: 0)

    assert {:error, :revision_required} = Events.run(event.id, owner, {:reorder, [item.id]})

    assert {:error, :invalid_order} =
             Events.run(event.id, owner, {:reorder, [item.id, item.id]}, expected_rev: 1)

    assert {:error, :invalid_order} = Events.run(event.id, owner, {:reorder, []}, expected_rev: 1)

    assert {:error, %Ecto.Changeset{}} =
             Events.run(event.id, owner, {:update_item, item.id, %{planned_duration_seconds: 1}})

    assert {:error, :not_found} =
             Events.run(
               event.id,
               owner,
               {:update_item, Ecto.UUID.generate(), %{title: "Not found"}}
             )

    assert before_event == Events.get_event_for!(owner, event.id)
  end

  test "locks the settled prefix, accepts running duration changes, and records a new live baseline",
       %{owner: owner, event: event} do
    first = add_item_fixture(owner, event)
    second = add_item_fixture(owner, event)

    Repo.update!(
      change(first,
        status: :done,
        actual_started_at: event.starts_at,
        actual_ended_at: event.starts_at
      )
    )

    Repo.update!(change(second, status: :running, actual_started_at: event.starts_at))
    Repo.update!(change(event, status: :live))

    assert {:error, :locked} =
             Events.run(event.id, owner, {:update_item, first.id, %{title: "New"}})

    assert {:error, :locked} = Events.run(event.id, owner, {:delete_item, first.id})
    assert {:error, :locked} = Events.run(event.id, owner, {:delete_item, second.id})

    assert {:error, :locked} =
             Events.run(event.id, owner, {:update_item, second.id, %{notes: "Locked"}})

    assert {:error, :invalid_order} =
             Events.run(event.id, owner, {:reorder, [second.id, first.id]}, expected_rev: 2)

    user = user_fixture()
    member_fixture(event, user, :controller)
    controller = %Actor{kind: :controller, event_id: event.id, user_id: user.id}

    assert {:ok, 3} =
             Commands.apply(
               event.id,
               controller,
               {:update_item, second.id, %{planned_duration_seconds: 10}}
             )

    assert {:error, :forbidden} =
             Commands.apply(event.id, controller, {:add_item, %{title: "Forbidden"}})

    live_item = add_item_fixture(owner, event, %{title: "Extra", planned_duration_seconds: 35})
    assert live_item.added_while_live
    assert live_item.position == 3
    assert live_item.baseline_start_at == DateTime.add(event.starts_at, 70)
    assert live_item.baseline_duration_seconds == 35
    assert Events.get_event_for!(owner, event.id).rev == 4
  end

  test "updates event metadata and evaluation, and locks finished rundowns", %{
    owner: owner,
    event: event
  } do
    assert {:ok, 1} = Events.run(event.id, owner, {:update_event, %{venue: "Aula"}})
    assert {:error, %Ecto.Changeset{}} = Events.run(event.id, owner, {:update_event, %{name: ""}})
    assert {:ok, 2} = Events.run(event.id, owner, {:set_evaluation_notes, "Agenda tepat waktu"})
    assert %{venue: "Aula", rev: 2} = Events.get_event_for!(owner, event.id)

    Repo.update!(change(event, status: :live))

    assert {:error, :locked} =
             Events.run(event.id, owner, {:update_event, %{timezone: "Asia/Makassar"}})

    assert {:ok, 3} = Events.run(event.id, owner, {:update_event, %{name: "Acara baru"}})

    Repo.update!(change(event, status: :finished))
    assert {:error, :locked} = Events.run(event.id, owner, {:update_event, %{name: "Locked"}})

    assert {:error, :locked} =
             Events.run(
               event.id,
               owner,
               {:add_item, %{title: "Locked", planned_duration_seconds: 10}}
             )

    assert {:ok, 4} = Events.run(event.id, owner, {:set_evaluation_notes, "Evaluasi akhir"})

    assert %{rev: 4, evaluation_notes: "Evaluasi akhir", items: []} =
             Events.get_event_for!(owner, event.id)
  end
end
