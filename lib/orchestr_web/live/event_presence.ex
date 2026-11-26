# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.EventPresence do
  @moduledoc "Tracks event LiveView sessions and projects the safe presence metadata."

  import Phoenix.Component, only: [assign: 2]

  alias Orchestr.Clock
  alias OrchestrWeb.Presence

  @doc "Tracks the current user's tab under its stable user key."
  def member(socket, event_id, user, role) do
    track(socket, event_id, "user:#{user.id}", user.display_name, role)
  end

  @doc "Tracks crew tabs under their shared browser identifier."
  def crew(socket, event_id, browser_id, name, role) do
    track(socket, event_id, "crew:#{browser_id}", name, role)
  end

  @doc "Refreshes the list with one entry per stable presence key."
  def refresh(%{assigns: %{presence_topic: topic}} = socket) do
    participants =
      topic
      |> Presence.list()
      |> Enum.map(fn {_key, %{metas: metas}} ->
        metas |> Enum.min_by(&{&1.joined_at, &1.role}) |> Map.take([:name, :role, :joined_at])
      end)
      |> Enum.sort_by(&{String.downcase(&1.name), &1.joined_at, &1.role})

    assign(socket, online: participants)
  end

  def refresh(socket), do: socket

  @doc "Immediately removes the current tab from the topic."
  def leave(%{assigns: %{presence_topic: topic, presence_key: key}} = socket) do
    Presence.untrack(self(), topic, key)
    Phoenix.PubSub.unsubscribe(Orchestr.PubSub, topic)
    assign(socket, online: [])
  end

  def leave(socket), do: socket

  defp track(socket, event_id, key, name, role) do
    if Phoenix.LiveView.connected?(socket) do
      connect(socket, Presence.topic(event_id), key, name, role)
    else
      assign(socket, online: [])
    end
  end

  defp connect(%{assigns: %{presence_role: role}} = socket, _topic, _key, _name, role),
    do: socket

  defp connect(%{assigns: %{presence_key: key}} = socket, topic, key, name, role) do
    Presence.update(self(), topic, key, fn previous -> meta(name, role, previous.joined_at) end)
    socket |> assign(presence_role: role) |> refresh()
  end

  defp connect(socket, topic, key, name, role) do
    Phoenix.PubSub.subscribe(Orchestr.PubSub, topic)
    Presence.track(self(), topic, key, meta(name, role, DateTime.to_iso8601(Clock.now())))

    socket
    |> assign(presence_topic: topic, presence_key: key, presence_role: role)
    |> refresh()
  end

  defp meta(name, role, time), do: %{name: name, role: role, joined_at: time}
end
