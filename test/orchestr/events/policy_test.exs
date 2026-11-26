# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.PolicyTest do
  use ExUnit.Case, async: true

  alias Orchestr.Events.{Actor, Event, Policy, RundownItem}

  test "covers every action and role in the access matrix" do
    event = %Event{id: Ecto.UUID.generate(), owner_id: Ecto.UUID.generate()}
    running = %RundownItem{event_id: event.id, status: :running}
    pending = %{running | status: :pending}

    actors = [
      owner: %Actor{kind: :owner, user_id: event.owner_id},
      controller: %Actor{kind: :controller, user_id: Ecto.UUID.generate(), event_id: event.id},
      editor: %Actor{kind: :editor, user_id: Ecto.UUID.generate(), event_id: event.id},
      crew: %Actor{kind: :crew, event_id: event.id, view_role: :panggung},
      anonymous: %Actor{kind: :anonymous}
    ]

    matrix = [
      {[:view, :view_report], [:owner, :controller, :editor]},
      {[:start_event, :start_item, :finish_item, :skip_item, :undo_last, :set_run_note],
       [:owner, :controller]},
      {[
         :finish_event,
         :update_event,
         :manage_members,
         :manage_invites,
         :manage_crew_links,
         :delete_event
       ], [:owner]},
      {[
         :add_item,
         :delete_item,
         :reorder,
         :set_evaluation_notes,
         {:update_item, pending, %{title: "Edit"}}
       ], [:owner, :editor]},
      {[{:update_item, running, %{planned_duration_seconds: 10}}],
       [:owner, :controller, :editor]},
      {[{:update_item, running, %{title: "Edit", planned_duration_seconds: 10}}],
       [:owner, :editor]},
      {[{:view_crew, :panggung}], [:owner, :controller, :editor, :crew]},
      {[{:view_crew, :konsumsi}, {:view_crew, :semua}], [:owner, :controller, :editor]},
      {[{:view_crew, :invalid}, :unknown], []}
    ]

    for {commands, allowed} <- matrix, command <- commands, {kind, actor} <- actors do
      assert Policy.can?(actor, command, event) == kind in allowed,
             "unexpected access for #{kind} to #{inspect(command)}"
    end

    for {kind, actor} <- actors do
      assert Policy.can?(actor, :create_event, nil) == kind in [:owner, :controller, :editor]
    end

    other_event = %{event | id: Ecto.UUID.generate(), owner_id: Ecto.UUID.generate()}

    for {_kind, actor} <- actors do
      refute Policy.can?(actor, :view, other_event)
      refute Policy.can?(actor, {:view_crew, :panggung}, other_event)
    end
  end
end
