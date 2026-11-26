# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Crew.View do
  @moduledoc "Projects the fields a crew link is authorized to display."

  alias Orchestr.Crew.Grant
  alias Orchestr.Events.{Access, Actor, Policy, Schedule}

  @enforce_keys [:event, :items, :running, :next, :rev, :server_now, :view_role, :expires_at]
  defstruct @enforce_keys
  @type t :: %__MODULE__{}

  @doc false
  def build(snapshot, %Grant{} = grant, now) do
    with %{event_id: event_id, view_role: role} = link <-
           Enum.find(snapshot.access.links, &(&1.id == grant.link_id)),
         true <- event_id == grant.event_id and Access.active?(link, now),
         actor = %Actor{kind: :crew, event_id: event_id, view_role: role},
         true <- Policy.can?(actor, {:view_crew, role}, snapshot.event) do
      {:ok, project(snapshot, link, now)}
    else
      _ -> {:error, :invalid_link}
    end
  end

  defp project(%{event: event, items: items}, link, now) do
    rows = Enum.zip(items, Schedule.compute(event, items, now))
    role = link.view_role

    visible =
      for {item, row} <- rows, visible?(item, role), do: visible_item(item, row, role)

    %__MODULE__{
      event: Map.take(event, [:id, :name, :starts_at, :venue, :timezone, :status]),
      items: visible,
      running: running(rows, role),
      next: Enum.find(visible, &(&1.status == :pending)),
      rev: event.rev,
      server_now: now,
      view_role: role,
      expires_at: link.expires_at
    }
  end

  defp visible?(item, role), do: role == :semua or item.audiences == [] or role in item.audiences

  defp visible_item(item, row, role) do
    item
    |> Map.take([:id, :title, :status, :notes, :person_in_charge, :planned_duration_seconds])
    |> Map.merge(
      Map.take(row, [:planned_start, :projected_start, :projected_end, :delay_seconds])
    )
    |> Map.put(:role_notes, notes(item.role_notes, role))
  end

  defp running(rows, role) do
    case Enum.find(rows, fn {item, _row} -> item.status == :running end) do
      nil ->
        nil

      {item, row} ->
        card =
          if visible?(item, role),
            do: visible_item(item, row, role),
            else: Map.take(item, [:id, :title])

        Map.put(
          card,
          :target_at,
          DateTime.add(item.actual_started_at, item.planned_duration_seconds)
        )
    end
  end

  defp notes(notes, :semua), do: notes
  defp notes(notes, role), do: Map.take(notes, [Atom.to_string(role)])
end
