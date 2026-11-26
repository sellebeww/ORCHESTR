# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.EventSync do
  @moduledoc "Subscribes an authorized LiveView and schedules recovery reads."

  alias Orchestr.Events

  @doc "Subscribes before the connected LiveView takes its initial snapshot."
  def subscribe(socket, event_id) do
    if Phoenix.LiveView.connected?(socket) do
      Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.topic(event_id))
      Process.send_after(self(), :event_resync, 1 + :erlang.phash2(self(), interval()))
    end

    socket
  end

  @doc "Schedules the next recovery read."
  def schedule_next do
    Process.send_after(self(), :event_resync, interval())
  end

  defp interval, do: Application.fetch_env!(:orchestr, :resync_interval_ms)
end
