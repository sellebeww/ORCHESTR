# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.Presence do
  @moduledoc "Tracks the visible participants in an event."

  use Phoenix.Presence,
    otp_app: :orchestr,
    pubsub_server: Orchestr.PubSub

  @doc "Returns the Presence topic for an event."
  def topic(event_id), do: "presence:event:#{event_id}"
end
