# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.Commands do
  @moduledoc "Applies transactional rundown and event metadata commands."

  import Ecto.Changeset, only: [change: 2]
  import Ecto.Query

  alias Orchestr.Clock
  alias Orchestr.Crew.Link

  alias Orchestr.Events.{
    Access,
    Actor,
    Event,
    EventServer,
    Policy,
    RunCommands,
    RundownItem,
    RunLog,
    Schedule
  }

  alias Orchestr.Repo

  @type command ::
          {:add_item, map()}
          | {:update_item, Ecto.UUID.t(), map()}
          | {:delete_item, Ecto.UUID.t()}
          | {:reorder, [Ecto.UUID.t()]}
          | {:update_event, map()}
          | :delete_event
          | {:set_evaluation_notes, String.t() | nil}
          | RunCommands.command()
          | Access.command()

  @type reason ::
          :not_found
          | :forbidden
          | :stale
          | :revision_required
          | :locked
          | :invalid_order
          | :unavailable
          | :empty_rundown
          | :out_of_order
          | :undo_unavailable
          | :invalid_link
          | :unsupported
          | Ecto.Changeset.t()

  @doc "Applies an authorized command and returns its committed revision."
  @spec apply(Ecto.UUID.t(), Actor.t(), command(), keyword()) ::
          {:ok, non_neg_integer() | String.t() | :deleted} | {:error, reason()}
  def apply(event_id, actor, command, opts \\ []) do
    EventServer.run(event_id, actor, command, opts)
  end

  @doc false
  def commit(event_id, actor, command, opts) do
    Repo.transact(fn ->
      with {:ok, event} <- lock_event(event_id),
           items <- load_items(event.id),
           actor <- Access.current_actor(actor, event),
           :ok <- authorize(actor, event, command, items),
           :ok <- check_revision(event.rev, command, opts),
           :ok <- check_status(event, command) do
        persist(event, items, actor, command)
      end
    end)
  end

  defp persist(%Event{status: :draft} = event, _items, _actor, :delete_event) do
    if Repo.exists?(from log in RunLog, where: log.event_id == ^event.id) do
      {:error, :locked}
    else
      links = Repo.all(from link in Link, where: link.event_id == ^event.id, select: link.id)

      with {:ok, _deleted} <- Repo.delete(event) do
        {:ok, {:deleted, %{event | rev: event.rev + 1}, links}}
      end
    end
  end

  defp persist(_event, _items, _actor, :delete_event), do: {:error, :locked}

  defp persist(event, items, actor, command) do
    with {:ok, changeset, result, revoked} <- apply_command(event, items, actor, command),
         {:ok, updated} <- changeset |> change(rev: event.rev + 1) |> Repo.update() do
      {:ok, {snapshot(updated), result || updated.rev, revoked}}
    end
  end

  @doc false
  def load(event_id) do
    case Repo.get(Event, event_id) do
      nil -> {:error, :not_found}
      event -> {:ok, snapshot(event)}
    end
  end

  defp snapshot(event) do
    %{
      event: event,
      items: load_items(event.id),
      logs: latest_logs(event.id),
      access: Access.snapshot(event.id)
    }
  end

  defp latest_logs(id) do
    latest = from log in RunLog, where: log.event_id == ^id, select: max(log.rev_after)

    Repo.all(from log in RunLog, where: log.event_id == ^id and log.rev_after == subquery(latest))
    |> Enum.sort_by(&Map.get(&1.payload, "sequence", 0))
  end

  defp apply_command(event, items, actor, command) do
    if Access.permission(command) do
      with {:ok, result, revoked} <- Access.mutate(event, actor, command, Clock.now()) do
        {:ok, change(event, %{}), result, revoked}
      end
    else
      with {:ok, changeset} <- apply_rundown_command(event, items, actor, command) do
        {:ok, changeset, nil, []}
      end
    end
  end

  defp apply_rundown_command(event, items, actor, command) do
    if command_kind(command) in [
         :start_event,
         :start_item,
         :finish_item,
         :skip_item,
         :undo_last,
         :finish_event,
         :set_run_note
       ] do
      RunCommands.mutate(event, items, latest_logs(event.id), actor, command, Clock.now())
    else
      mutate(event, items, command)
    end
  end

  defp command_kind(command) when is_tuple(command) and tuple_size(command) > 0,
    do: elem(command, 0)

  defp command_kind(command), do: command

  defp lock_event(id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %Event{} = event <- Repo.one(from e in Event, where: e.id == ^id, lock: "FOR UPDATE") do
      {:ok, event}
    else
      _ -> {:error, :not_found}
    end
  end

  defp load_items(id) do
    Repo.all(from item in RundownItem, where: item.event_id == ^id, order_by: item.position)
  end

  defp authorize(actor, event, {:update_item, item_id, attrs}, items) do
    authorize_command(actor, event, {:update_item, find_item(items, item_id), attrs})
  end

  defp authorize(actor, event, command, _items) do
    authorize_command(actor, event, Access.permission(command) || command)
  end

  defp authorize_command(actor, event, :accept_invite) do
    if Policy.can?(actor, :accept_invite, event), do: :ok, else: {:error, :invalid_link}
  end

  defp authorize_command(actor, event, command) do
    if Policy.can?(actor, command, event), do: :ok, else: {:error, :forbidden}
  end

  defp check_revision(rev, command, opts) do
    case Keyword.fetch(opts, :expected_rev) do
      {:ok, ^rev} ->
        :ok

      {:ok, _other} ->
        {:error, :stale}

      :error when is_tuple(command) and elem(command, 0) in [:reorder, :start_item] ->
        {:error, :revision_required}

      :error ->
        :ok
    end
  end

  defp check_status(_event, {:set_evaluation_notes, _notes}), do: :ok

  defp check_status(%Event{status: :finished}, command) do
    if Access.permission(command), do: :ok, else: {:error, :locked}
  end

  defp check_status(_event, _command), do: :ok

  defp mutate(event, items, {:add_item, attrs}) when is_map(attrs) do
    item = %RundownItem{event_id: event.id, position: length(items) + 1}

    with {:ok, changeset} <- prepare_new_item(event, items, RundownItem.changeset(item, attrs)),
         {:ok, _item} <- Repo.insert(changeset) do
      {:ok, change(event, %{})}
    end
  end

  defp mutate(event, items, {:update_item, id, attrs}) when is_map(attrs) do
    with %RundownItem{} = item <- find_item(items, id),
         :ok <- editable?(item, attrs),
         {:ok, _item} <- item |> RundownItem.changeset(attrs) |> Repo.update() do
      {:ok, change(event, %{})}
    else
      nil -> {:error, :not_found}
      error -> error
    end
  end

  defp mutate(event, items, {:delete_item, id}) do
    with %RundownItem{status: :pending} = item <- find_item(items, id),
         {:ok, _item} <- Repo.delete(item) do
      Repo.update_all(
        from(other in RundownItem,
          where: other.event_id == ^event.id and other.position > ^item.position
        ),
        inc: [position: -1]
      )

      {:ok, change(event, %{})}
    else
      nil -> {:error, :not_found}
      %RundownItem{} -> {:error, :locked}
      error -> error
    end
  end

  defp mutate(event, items, {:reorder, ids}) when is_list(ids) do
    if valid_order?(items, ids) do
      with {:ok, _result} <- persist_order(event.id, ids) do
        {:ok, change(event, %{})}
      end
    else
      {:error, :invalid_order}
    end
  end

  defp mutate(event, _items, {:update_event, attrs}) when is_map(attrs) do
    if event.status == :live and time_fields?(attrs) do
      {:error, :locked}
    else
      {:ok, Event.changeset(event, attrs)}
    end
  end

  defp mutate(event, _items, {:set_evaluation_notes, notes}),
    do: {:ok, Event.evaluation_changeset(event, %{evaluation_notes: notes})}

  defp mutate(_event, _items, _command), do: {:error, :unsupported}

  defp prepare_new_item(_event, _items, %{valid?: false} = changeset),
    do: {:error, %{changeset | action: :insert}}

  defp prepare_new_item(%Event{status: :live} = event, items, changeset) do
    baseline =
      event |> Schedule.compute(items, Clock.now()) |> then(&Schedule.planned_end(event, &1))

    {:ok,
     change(changeset,
       added_while_live: true,
       baseline_start_at: baseline,
       baseline_duration_seconds: Ecto.Changeset.get_field(changeset, :planned_duration_seconds)
     )}
  end

  defp prepare_new_item(_event, _items, changeset), do: {:ok, changeset}

  defp editable?(%RundownItem{status: :pending}, _attrs), do: :ok

  defp editable?(%RundownItem{status: :running}, attrs) do
    allowed = [:planned_duration_seconds, :duration_minutes, :duration_seconds]
    keys = allowed ++ Enum.map(allowed, &Atom.to_string/1)

    if map_size(attrs) > 0 and Enum.all?(Map.keys(attrs), &(&1 in keys)),
      do: :ok,
      else: {:error, :locked}
  end

  defp editable?(_item, _attrs), do: {:error, :locked}

  defp find_item(items, id), do: Enum.find(items, &(&1.id == id))

  defp valid_order?(items, ids) do
    prefix = items |> Enum.take_while(&(&1.status != :pending)) |> Enum.map(& &1.id)
    current_ids = Enum.map(items, & &1.id)

    length(ids) == length(current_ids) and
      MapSet.new(ids) == MapSet.new(current_ids) and
      Enum.take(ids, length(prefix)) == prefix
  end

  defp persist_order(event_id, ids) do
    Repo.query(
      """
      UPDATE rundown_items AS item
      SET position = requested.position
      FROM unnest($2::uuid[]) WITH ORDINALITY AS requested(id, position)
      WHERE item.event_id = $1 AND item.id = requested.id
      """,
      [Ecto.UUID.dump!(event_id), Enum.map(ids, &Ecto.UUID.dump!/1)]
    )
  end

  defp time_fields?(attrs) do
    Enum.any?([:starts_at, :local_start, :timezone], fn key ->
      Map.has_key?(attrs, key) or Map.has_key?(attrs, Atom.to_string(key))
    end)
  end
end
