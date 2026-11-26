# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.SchemaTest do
  use Orchestr.DataCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Events.{Event, RundownItem, RunLog}

  test "validates event metadata and treats positions and revisions as internal fields" do
    attrs = %{
      name: String.duplicate("a", 121),
      timezone: "No/Such_Zone",
      venue: String.duplicate("b", 121)
    }

    assert %{name: [_], timezone: [_], venue: [_], starts_at: [_]} =
             errors_on(Event.changeset(%Event{}, attrs))

    assert %{evaluation_notes: [_]} =
             errors_on(
               Event.evaluation_changeset(%Event{}, %{
                 evaluation_notes: String.duplicate("a", 4001)
               })
             )
  end

  test "validates item boundaries, notes, and the four audience roles" do
    attrs = %{
      title: String.duplicate("a", 121),
      planned_duration_seconds: 9,
      person_in_charge: String.duplicate("b", 81),
      notes: String.duplicate("c", 1001),
      audiences: ["semua"],
      role_notes: %{"unknown" => "wrong"}
    }

    assert %{
             title: [_],
             planned_duration_seconds: [_],
             person_in_charge: [_],
             notes: [_],
             audiences: [_],
             role_notes: [_]
           } = errors_on(RundownItem.changeset(%RundownItem{}, attrs))

    for seconds <- [10, 43_200] do
      assert RundownItem.changeset(%RundownItem{}, %{
               title: "Item",
               planned_duration_seconds: seconds,
               audiences: RundownItem.roles()
             }).valid?
    end

    refute RundownItem.changeset(%RundownItem{}, %{
             title: "Item",
             planned_duration_seconds: 43_201
           }).valid?

    refute RundownItem.changeset(%RundownItem{}, %{
             title: "Item",
             duration_minutes: 1,
             duration_seconds: 60
           }).valid?

    refute RundownItem.changeset(%RundownItem{}, %{
             title: "Item",
             planned_duration_seconds: 90,
             role_notes: %{"panggung" => String.duplicate("a", 501)}
           }).valid?

    refute RundownItem.run_note_changeset(%RundownItem{}, %{run_note: String.duplicate("a", 301)}).valid?
  end

  test "the database enforces one running item and unique positions per event" do
    owner = user_fixture()
    event = event_fixture(owner)
    first = add_item_fixture(owner, event)
    second = add_item_fixture(owner, event)
    Repo.update!(change(first, status: :running))

    running =
      second
      |> change(status: :running)
      |> unique_constraint(:status, name: :rundown_items_one_running_index)

    assert {:error, failed} = Repo.update(running, mode: :savepoint)
    assert %{status: [_]} = errors_on(failed)

    position =
      second
      |> change(position: 1)
      |> unique_constraint(:position, name: :rundown_items_event_id_position_key)

    assert {:error, failed} = Repo.update(position, mode: :savepoint)
    assert %{position: [_]} = errors_on(failed)

    other_event = event_fixture(owner)
    other = add_item_fixture(owner, other_event)
    assert %{status: :running} = Repo.update!(change(other, status: :running))
  end

  test "the database keeps historical item references on append-only log rows" do
    owner = user_fixture()
    event = event_fixture(owner)
    item = add_item_fixture(owner, event)

    log =
      Repo.insert!(
        RunLog.changeset(%RunLog{}, %{
          event_id: event.id,
          actor_user_id: owner.id,
          item_id: item.id,
          at: event.starts_at,
          kind: :item_skipped,
          group_id: Ecto.UUID.generate(),
          rev_after: 1
        })
      )

    Repo.delete!(item)
    assert Repo.get!(RunLog, log.id).item_id == item.id
    refute :projected_start in RundownItem.__schema__(:fields)
    refute :projected_end in RundownItem.__schema__(:fields)
  end
end
