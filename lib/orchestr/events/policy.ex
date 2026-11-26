# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.Policy do
  @moduledoc "Checks event permissions and scoped crew views."

  alias Orchestr.Events.{Actor, Event, RundownItem}

  @timing [:start_event, :start_item, :finish_item, :skip_item, :undo_last, :set_run_note]
  @owner_only [
    :finish_event,
    :update_event,
    :manage_members,
    :manage_invites,
    :manage_crew_links,
    :delete_event
  ]
  @editing [:add_item, :update_item, :delete_item, :reorder, :set_evaluation_notes]
  @view_roles [:semua | RundownItem.roles()]

  @doc "Checks whether an actor can attempt an action on the given event."
  @spec can?(Actor.t(), atom() | tuple(), Event.t() | nil) :: boolean()
  def can?(%Actor{kind: kind, user_id: user_id}, :create_event, nil)
      when kind in [:owner, :controller, :editor],
      do: is_binary(user_id)

  def can?(%Actor{kind: :owner, user_id: user_id}, command, %Event{owner_id: owner_id})
      when is_binary(user_id) and user_id == owner_id,
      do: owner_command?(command)

  def can?(%Actor{kind: kind, event_id: event_id, user_id: user_id}, command, %Event{id: event_id})
      when kind in [:controller, :editor] and is_binary(event_id) and is_binary(user_id),
      do: member_command?(kind, command, event_id)

  def can?(%Actor{kind: :crew, event_id: event_id, view_role: role}, {:view_crew, role}, %Event{
        id: event_id
      })
      when is_binary(event_id) and role in @view_roles,
      do: true

  def can?(%Actor{kind: :anonymous, user_id: user_id, event_id: id}, :accept_invite, %Event{
        id: id,
        owner_id: owner
      })
      when is_binary(user_id) and user_id != owner,
      do: true

  def can?(_, _, _), do: false

  defp owner_command?({:view_crew, role}), do: role in @view_roles

  defp owner_command?(command),
    do: action(command) in (@timing ++ @owner_only ++ @editing ++ [:view, :view_report])

  defp member_command?(_kind, {:view_crew, role}, _event_id), do: role in @view_roles

  defp member_command?(
         :controller,
         {:update_item, %RundownItem{event_id: event_id, status: :running}, attrs},
         event_id
       )
       when is_map(attrs),
       do:
         Enum.sort(Map.keys(attrs)) in [
           [:planned_duration_seconds],
           ["planned_duration_seconds"],
           [:duration_minutes, :duration_seconds],
           ["duration_minutes", "duration_seconds"]
         ]

  defp member_command?(:controller, command, _event_id),
    do: action(command) in (@timing ++ [:view, :view_report])

  defp member_command?(:editor, command, _event_id),
    do: action(command) in (@editing ++ [:view, :view_report])

  defp action(command) when is_tuple(command) and tuple_size(command) > 0, do: elem(command, 0)
  defp action(command), do: command
end
