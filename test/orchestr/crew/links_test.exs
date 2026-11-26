# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Crew.LinksTest do
  use Orchestr.DataCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Crew.Link
  alias Orchestr.Events
  alias Orchestr.Tokens

  test "stores only the digest, expires after 30 days and rotates linked grants atomically" do
    owner = user_fixture()
    event = event_fixture(owner)

    assert {:ok, token} =
             Events.run(
               event.id,
               owner,
               {:create_crew_link, %{view_role: :konsumsi, label: "Pagi"}}
             )

    assert {:ok, grant} = Events.crew_grant(token)
    row = Repo.get!(Link, grant.link_id)
    assert {:ok, row.token_hash} == Tokens.digest(token)
    assert row.token_hash != token
    assert DateTime.diff(row.expires_at, row.inserted_at) in (30 * 86_400 - 1)..(30 * 86_400)
    assert {:ok, replacement} = Events.run(event.id, owner, {:rotate_crew_link, grant.link_id})
    refute token == replacement
    assert {:error, :invalid_link} = Events.crew_grant(token)
    assert {:error, :invalid_link} = Events.view(event.id, grant)
    assert {:ok, new_grant} = Events.crew_grant(replacement)
    assert new_grant.link_id != grant.link_id
    assert %{view_role: :konsumsi, label: "Pagi"} = Repo.get!(Link, new_grant.link_id)

    now = Orchestr.Clock.now()
    Repo.get!(Link, new_grant.link_id) |> change(expires_at: now) |> Repo.update!()
    assert {:error, :invalid_link} = Events.crew_grant(replacement)
  end

  test "only the owner can create or rotate links and IDs cannot cross event boundaries" do
    owner = user_fixture()
    other = user_fixture()
    event = event_fixture(owner)
    other_event = event_fixture(other)
    member_fixture(event, other, :editor)

    assert {:error, :forbidden} =
             Events.run(event.id, other, {:create_crew_link, %{view_role: :semua}})

    assert {:ok, token} = Events.run(event.id, owner, {:create_crew_link, %{view_role: :semua}})
    assert {:ok, grant} = Events.crew_grant(token)

    assert {:error, :not_found} =
             Events.run(other_event.id, other, {:rotate_crew_link, grant.link_id})

    assert {:error, :invalid_link} = Events.view(other_event.id, grant)
    assert {:ok, _} = Events.crew_grant(token)
  end
end
