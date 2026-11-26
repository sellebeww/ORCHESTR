# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.AccessMatrixTest do
  use Orchestr.DataCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Events
  alias Orchestr.Events.Actor

  test "stored roles govern each command family even when the presented actor asserts a different role" do
    owner = user_fixture()
    controller = user_fixture()
    editor = user_fixture()
    outsider = user_fixture()
    event = event_fixture(owner)
    member_fixture(event, controller, :controller)
    member_fixture(event, editor, :editor)
    item = add_item_fixture(owner, event)
    assert {:ok, 2} = Events.run(event.id, owner, :start_event)
    assert {:ok, 3} = Events.run(event.id, owner, {:start_item, item.id}, expected_rev: 2)

    identities = [
      owner: owner,
      controller: controller,
      editor: Actor.owner(editor),
      anonymous: outsider,
      crew: %Actor{kind: :crew, event_id: event.id, view_role: :semua}
    ]

    for {commands, allowed} <- matrix(item.id),
        command <- commands,
        {role, identity} <- identities do
      result = Events.run(event.id, identity, command, expected_rev: 0)
      expected = if role in allowed, do: :stale, else: :forbidden

      assert result == {:error, expected},
             "unexpected authorization for #{role} on #{inspect(command)}"
    end

    assert {:ok, %{rev: 3}} = Events.view(event.id, owner)
  end

  defp matrix(id) do
    owner = [:owner]
    timing = [:owner, :controller]
    editors = [:owner, :editor]

    [
      {[
         :start_event,
         {:start_item, id},
         {:finish_item, id},
         {:skip_item, id},
         :undo_last,
         {:set_run_note, id, "note"}
       ], timing},
      {[
         :finish_event,
         {:update_event, %{}},
         :delete_event,
         {:create_invite, %{}},
         {:revoke_invite, id},
         {:create_crew_link, %{}},
         {:rotate_crew_link, id},
         {:revoke_crew_link, id},
         {:change_member, id, %{}},
         {:remove_member, id}
       ], owner},
      {[
         {:add_item, %{}},
         {:delete_item, id},
         {:reorder, [id]},
         {:set_evaluation_notes, "note"},
         {:update_item, id, %{title: "new"}}
       ], editors},
      {[{:update_item, id, %{planned_duration_seconds: 91}}], [:owner, :controller, :editor]}
    ]
  end
end
