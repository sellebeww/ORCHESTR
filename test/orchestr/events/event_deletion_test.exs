# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.EventDeletionTest do
  use Orchestr.DataCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Crew.Link
  alias Orchestr.Events
  alias Orchestr.Events.{Event, EventInvite, EventMember, RundownItem, RunLog}
  alias Orchestr.Events.Registry, as: EventRegistry
  alias Orchestr.Repo

  test "only the owner can delete a draft and the database removes dependent records" do
    owner = user_fixture()
    editor = user_fixture()
    event = event_fixture(owner)
    item = add_item_fixture(owner, event)
    member = member_fixture(event, editor, :editor)

    assert {:ok, _invite} = Events.run(event.id, owner, {:create_invite, %{role: :editor}})
    assert {:ok, token} = Events.run(event.id, owner, {:create_crew_link, %{view_role: :semua}})
    assert {:ok, grant} = Events.crew_grant(token)
    assert {:ok, %{invites: [invite]}} = Events.settings(event.id, owner)

    assert {:error, :forbidden} = Events.run(event.id, editor, :delete_event)
    assert {:error, :stale} = Events.run(event.id, owner, :delete_event, expected_rev: 0)

    Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.topic(event.id))
    Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.crew_topic(grant.link_id))

    assert {:ok, :deleted} = Events.run(event.id, owner, :delete_event)
    assert_receive {:event_changed, %{event_id: id, kind: :deleted}}
    assert id == event.id
    assert_receive :revoked
    assert Registry.lookup(EventRegistry, event.id) == []
    assert {:error, :not_found} = Events.view(event.id, owner)
    assert {:error, :invalid_link} = Events.crew_grant(token)

    for {schema, id} <- [
          {Event, event.id},
          {RundownItem, item.id},
          {EventMember, member.id},
          {EventInvite, invite.id},
          {Link, grant.link_id}
        ] do
      refute Repo.get(schema, id)
    end
  end

  test "live and finished events retain their rundown and history" do
    owner = user_fixture()
    event = event_fixture(owner)
    item = add_item_fixture(owner, event)
    assert {:ok, _rev} = Events.run(event.id, owner, :start_event)
    assert {:error, :locked} = Events.run(event.id, owner, :delete_event)
    assert {:ok, _rev} = Events.run(event.id, owner, :finish_event)
    assert {:error, :locked} = Events.run(event.id, owner, :delete_event)

    assert Repo.get!(Event, event.id).status == :finished
    assert Repo.get!(RundownItem, item.id).status == :skipped
    assert Repo.exists?(from log in RunLog, where: log.event_id == ^event.id)
  end
end
