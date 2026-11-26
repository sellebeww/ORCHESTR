# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.View do
  @moduledoc "A calculated event snapshot for an authorized member."

  alias Orchestr.Events.{Actor, Event, RunCommands, RundownItem, Schedule}

  @enforce_keys [:event, :items, :schedule, :rev, :server_now]
  defstruct @enforce_keys ++ [:undo_until, :actor]

  @type t :: %__MODULE__{
          event: Event.t(),
          items: [RundownItem.t()],
          schedule: [Schedule.Row.t()],
          rev: non_neg_integer(),
          server_now: DateTime.t(),
          actor: Actor.t(),
          undo_until: DateTime.t() | nil
        }

  @doc false
  def build(%{event: event, items: items, logs: logs}, now, actor) do
    %__MODULE__{
      event: event,
      items: items,
      schedule: Schedule.compute(event, items, now),
      rev: event.rev,
      server_now: now,
      actor: actor,
      undo_until: RunCommands.undo_deadline(event, logs, now)
    }
  end
end
