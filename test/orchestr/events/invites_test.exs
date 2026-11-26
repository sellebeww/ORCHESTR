# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.InvitesTest do
  use Orchestr.DataCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Events
  alias Orchestr.Events.{EventInvite, EventMember}
  alias Orchestr.Tokens

  test "stores digests, consumes once per member, and attaches the invited role" do
    owner = user_fixture()
    member = user_fixture()
    event = event_fixture(owner)
    assert {:ok, token} = Events.run(event.id, owner, {:create_invite, %{role: :editor}})
    assert {:ok, %{id: id, event_id: event_id} = reference} = Events.invite_reference(token)
    assert event_id == event.id
    row = Repo.get!(EventInvite, id)
    assert {:ok, row.token_hash} == Tokens.digest(token)
    assert row.token_hash != token
    assert row.max_uses == 10
    assert DateTime.diff(row.expires_at, row.inserted_at) in (7 * 86_400 - 1)..(7 * 86_400)
    assert {:error, :invalid_link} = Events.accept_invite(reference, owner)
    assert {:ok, ^event_id} = Events.accept_invite(reference, member)
    assert {:error, :invalid_link} = Events.accept_invite(reference, member)
    assert Repo.get!(EventInvite, id).uses_count == 1
    assert Repo.get_by!(EventMember, event_id: event_id, user_id: member.id).role == :editor
    assert [%{id: ^event_id}] = Events.list_events_for(member)
  end

  test "revocation and expiry invalidate existing references" do
    owner = user_fixture()
    user = user_fixture()
    event = event_fixture(owner)
    assert {:ok, token} = Events.run(event.id, owner, {:create_invite, %{role: :controller}})
    assert {:ok, ref} = Events.invite_reference(token)
    assert {:ok, 2} = Events.run(event.id, owner, {:revoke_invite, ref.id})
    assert {:error, :invalid_link} = Events.invite_reference(token)
    assert {:error, :invalid_link} = Events.accept_invite(ref, user)

    assert {:ok, token} = Events.run(event.id, owner, {:create_invite, %{role: :editor}})
    assert {:ok, ref} = Events.invite_reference(token)
    now = Orchestr.Clock.now()
    Repo.get!(EventInvite, ref.id) |> change(expires_at: now) |> Repo.update!()
    assert {:error, :invalid_link} = Events.invite_reference(token)
    assert {:error, :invalid_link} = Events.preview_invite(ref, user)
    assert {:error, :invalid_link} = Events.accept_invite(ref, user)
    assert Repo.get!(EventInvite, ref.id).uses_count == 0
  end
end

defmodule Orchestr.Events.InviteRaceTest do
  use ExUnit.Case, async: false

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Ecto.Adapters.SQL.Sandbox
  alias Orchestr.Events
  alias Orchestr.Events.{EventInvite, EventMember}
  alias Orchestr.Repo

  @tag :invite_race
  test "two independent checkouts compete for the final invitation use" do
    Sandbox.unboxed_run(Repo, fn ->
      users = [owner | applicants] = for _ <- 1..3, do: user_fixture()
      event = event_fixture(owner)

      try do
        race(event, owner, applicants)
      after
        Repo.delete!(event)
        Enum.each(users, &Repo.delete!/1)
      end
    end)
  end

  defp race(event, owner, applicants) do
    assert {:ok, token} =
             Events.run(event.id, owner, {:create_invite, %{role: :controller, max_uses: 1}})

    assert {:ok, reference} = Events.invite_reference(token)
    parent = self()

    tasks =
      Enum.map(applicants, fn user ->
        Task.async(fn -> accept_when_ready(parent, reference, user) end)
      end)

    for _ <- tasks, do: assert_receive(:ready, 1000)
    Enum.each(tasks, &send(&1.pid, :go))
    assert Enum.sort(Task.await_many(tasks)) == [{:error, :invalid_link}, {:ok, event.id}]
    assert Repo.get!(EventInvite, reference.id).uses_count == 1
    assert [%{role: :controller}] = Repo.all(EventMember)
    assert {:error, :invalid_link} = Events.invite_reference(token)
  end

  defp accept_when_ready(parent, reference, user) do
    Sandbox.unboxed_run(Repo, fn ->
      send(parent, :ready)

      receive do
        :go -> Events.accept_invite(reference, user)
      end
    end)
  end
end
