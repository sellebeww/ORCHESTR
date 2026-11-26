# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.RunCommands do
  @moduledoc "Applies timing transitions within the event command transaction."

  import Ecto.Changeset, only: [change: 2]

  alias Orchestr.Events.{Actor, Event, RundownItem, RunLog, Schedule}
  alias Orchestr.Repo

  @type command ::
          :start_event
          | {:start_item, Ecto.UUID.t()}
          | {:finish_item, Ecto.UUID.t()}
          | {:finish_item, Ecto.UUID.t(), String.t() | nil}
          | {:skip_item, Ecto.UUID.t()}
          | :undo_last
          | :finish_event
          | {:set_run_note, Ecto.UUID.t(), String.t() | nil}

  @doc "Returns the undo deadline for the current revision if it is still available."
  @spec undo_deadline(Event.t(), [RunLog.t()], DateTime.t()) :: DateTime.t() | nil
  def undo_deadline(
        %Event{status: :live, rev: rev},
        [%RunLog{rev_after: rev, at: at} | _] = logs,
        now
      ) do
    deadline = DateTime.add(at, Application.fetch_env!(:orchestr, :undo_window_seconds))

    if Enum.all?(logs, &(&1.kind in [:item_started, :item_finished, :item_skipped])) and
         not DateTime.before?(now, at) and not DateTime.after?(now, deadline) do
      deadline
    end
  end

  def undo_deadline(_event, _logs, _now), do: nil

  @doc false
  @spec mutate(Event.t(), [RundownItem.t()], [RunLog.t()], Actor.t(), command(), DateTime.t()) ::
          {:ok, Ecto.Changeset.t()} | {:error, term()}
  def mutate(event, items, logs, actor, command, now) do
    at = action_time(logs, now)

    with {:ok, changeset, entries} <- transition(event, items, logs, command, now, at),
         :ok <- persist_entries(event, actor, entries, at) do
      {:ok, changeset}
    end
  end

  defp transition(%Event{status: :draft} = event, items, _logs, :start_event, _now, at)
       when items != [] do
    rows = Schedule.compute(event, items, at)

    result =
      Enum.zip(items, rows)
      |> each_ok(fn {item, row} ->
        item
        |> change(
          baseline_start_at: row.planned_start,
          baseline_duration_seconds: item.planned_duration_seconds
        )
        |> Repo.update()
      end)

    with :ok <- result do
      {:ok, change(event, status: :live, live_started_at: at), [{:event_started, nil, %{}}]}
    end
  end

  defp transition(%Event{status: :draft}, [], _logs, :start_event, _now, _at),
    do: {:error, :empty_rundown}

  defp transition(%Event{status: :live} = event, items, logs, command, now, at),
    do: live_transition(event, items, logs, command, now, at)

  defp transition(_event, _items, _logs, _command, _now, _at), do: {:error, :locked}

  defp live_transition(event, items, _logs, {:start_item, id}, _now, at) do
    with {:ok, item} <- first_pending(items, id) do
      running = Enum.find(items, &(&1.status == :running))
      started = {:item_started, item, %{status: :running, actual_started_at: at}}
      actions = finish_running(running, at) ++ [started]
      {:ok, change(event, %{}), actions}
    end
  end

  defp live_transition(event, items, _logs, {:skip_item, id}, _now, _at) do
    with {:ok, item} <- first_pending(items, id) do
      {:ok, change(event, %{}), [{:item_skipped, item, %{status: :skipped}}]}
    end
  end

  defp live_transition(event, items, logs, {:finish_item, id}, now, at),
    do: live_transition(event, items, logs, {:finish_item, id, nil}, now, at)

  defp live_transition(event, items, _logs, {:finish_item, id, note}, _now, at) do
    with {:ok, item} <- find_with_status(items, id, [:running]) do
      attrs = finished_attrs(at)
      attrs = if is_nil(note), do: attrs, else: Map.put(attrs, :run_note, note)
      {:ok, change(event, %{}), [{:item_finished, item, attrs}]}
    end
  end

  defp live_transition(event, items, _logs, {:set_run_note, id, text}, _now, _at) do
    with {:ok, item} <- find_with_status(items, id, [:running, :done]),
         {:ok, _item} <-
           item |> RundownItem.run_note_changeset(%{run_note: text}) |> Repo.update() do
      {:ok, change(event, %{}), []}
    end
  end

  defp live_transition(event, items, _logs, :finish_event, _now, at) do
    running = Enum.find(items, &(&1.status == :running))

    skipped =
      for item <- items, item.status == :pending do
        {:item_skipped, item, %{status: :skipped, run_note: "Acara diakhiri"}}
      end

    changeset = change(event, status: :finished, finished_at: at)
    {:ok, changeset, finish_running(running, at) ++ skipped ++ [{:event_finished, nil, %{}}]}
  end

  defp live_transition(event, items, logs, :undo_last, now, _at) do
    with %DateTime{} <- undo_deadline(event, logs, now),
         :ok <- restore_items(items, logs) do
      [%{group_id: group_id} | _] = logs
      {:ok, change(event, %{}), [{:undo, nil, %{"undone_group_id" => group_id}}]}
    else
      nil -> {:error, :undo_unavailable}
      error -> error
    end
  end

  defp live_transition(_event, _items, _logs, _command, _now, _at), do: {:error, :locked}

  defp first_pending(items, id) do
    case Enum.find(items, &(&1.status == :pending)) do
      %RundownItem{id: ^id} = item -> {:ok, item}
      _ -> {:error, :out_of_order}
    end
  end

  defp find_with_status(items, id, statuses) do
    case Enum.find(items, &(&1.id == id and &1.status in statuses)) do
      nil -> {:error, :locked}
      item -> {:ok, item}
    end
  end

  defp finish_running(nil, _at), do: []
  defp finish_running(item, at), do: [{:item_finished, item, finished_attrs(at)}]

  defp finished_attrs(at), do: %{status: :done, actual_ended_at: at}

  defp persist_entries(event, actor, actions, at) do
    group_id = Ecto.UUID.generate()

    actions
    |> Enum.with_index()
    |> each_ok(fn {{kind, item, attrs}, sequence} ->
      with {:ok, payload} <- persist_item(item, attrs) do
        %RunLog{}
        |> RunLog.changeset(%{
          event_id: event.id,
          actor_user_id: actor.user_id,
          item_id: item && item.id,
          kind: kind,
          at: at,
          group_id: group_id,
          rev_after: event.rev + 1,
          payload: Map.put(payload, "sequence", sequence)
        })
        |> Repo.insert()
      end
    end)
  end

  defp persist_item(nil, payload), do: {:ok, payload}

  defp persist_item(item, attrs) do
    {note, state} = Map.pop(attrs, :run_note)
    changeset = change(item, state)

    changeset =
      if Map.has_key?(attrs, :run_note) do
        validated = RundownItem.run_note_changeset(item, %{run_note: note})
        Ecto.Changeset.merge(changeset, validated)
      else
        changeset
      end

    with {:ok, updated} <- Repo.update(changeset) do
      {:ok, %{"title" => item.title, "before" => timing(item), "after" => timing(updated)}}
    end
  end

  defp restore_items(items, logs) do
    by_id = Map.new(items, &{&1.id, &1})

    logs
    |> Enum.reverse()
    |> each_ok(fn log -> restore_item(Map.get(by_id, log.item_id), log.payload) end)
  end

  defp restore_item(%RundownItem{} = item, %{"after" => after_state, "before" => before_state}) do
    with true <- timing(item) == after_state,
         {:ok, restored} <- restored_attrs(before_state) do
      item |> change(restored) |> Repo.update()
    else
      _ -> {:error, :undo_unavailable}
    end
  end

  defp restore_item(_item, _payload), do: {:error, :undo_unavailable}

  defp restored_attrs(%{
         "status" => status,
         "started_at" => start_at,
         "ended_at" => end_at,
         "note" => note
       }) do
    with {:ok, status} <- Ecto.Enum.cast_value(RundownItem, :status, status),
         {:ok, start_at} <- Ecto.Type.cast(:utc_datetime_usec, start_at),
         {:ok, end_at} <- Ecto.Type.cast(:utc_datetime_usec, end_at) do
      {:ok,
       %{status: status, actual_started_at: start_at, actual_ended_at: end_at, run_note: note}}
    end
  end

  defp restored_attrs(_payload), do: :error

  defp timing(item) do
    %{
      "status" => Atom.to_string(item.status),
      "started_at" => item.actual_started_at && DateTime.to_iso8601(item.actual_started_at),
      "ended_at" => item.actual_ended_at && DateTime.to_iso8601(item.actual_ended_at),
      "note" => item.run_note
    }
  end

  defp each_ok(entries, function) do
    Enum.reduce_while(entries, :ok, fn entry, :ok ->
      case function.(entry) do
        {:ok, _record} -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  defp action_time([], now), do: now

  defp action_time([%RunLog{at: previous} | _], now),
    do: if(DateTime.before?(now, previous), do: previous, else: now)
end
