# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.EventsFixtures do
  @moduledoc "Builds events and rundown items for tests."

  alias Orchestr.Events
  alias Orchestr.Events.EventMember
  alias Orchestr.Repo

  def event_fixture(user, attrs \\ %{}) do
    {:ok, event} =
      Events.create_event(
        user,
        Map.merge(%{name: "Acara Kampus", starts_at: ~U[2026-11-26 02:00:00.000000Z]}, attrs)
      )

    event
  end

  def add_item_fixture(user, event, attrs \\ %{}) do
    {:ok, _rev} =
      Events.run(
        event.id,
        user,
        {:add_item, Map.merge(%{title: "Pembukaan", planned_duration_seconds: 60}, attrs)}
      )

    user |> Events.get_event_for!(event.id) |> Map.fetch!(:items) |> List.last()
  end

  def member_fixture(event, user, role) do
    %EventMember{event_id: event.id, user_id: user.id}
    |> EventMember.changeset(%{role: role})
    |> Repo.insert!()
  end
end
