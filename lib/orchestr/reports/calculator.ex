# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Reports.Calculator do
  @moduledoc "Calculates report metrics from the effective rundown and its frozen baseline."

  alias Orchestr.Events.{Event, RundownItem, Schedule}

  @default_tolerance 60

  @doc "Calculates the report. Without an observation time, live metrics stop at the last recorded time."
  @spec compute(Event.t(), [RundownItem.t()], keyword()) :: map()
  def compute(event, items, options \\ []) do
    observed = last_recorded_time(event, items)
    now = Keyword.get(options, :now, observed)
    now = if DateTime.before?(now, observed), do: observed, else: now
    tolerance = Keyword.get(options, :tolerance_seconds, @default_tolerance)

    rows = rows(event, items, now)
    planned = planned_total(rows)
    actual = difference(actual_end(event, now), event.live_started_at)
    starts = Enum.map(rows, & &1.start_delta_seconds)
    durations = for %{status: :done, duration_delta_seconds: delta} <- rows, do: delta

    %{
      items: rows,
      summary: %{
        planned_seconds: planned,
        actual_seconds: actual,
        delta_seconds: if(actual != nil, do: actual - planned),
        done_count: Enum.count(rows, &(&1.status == :done)),
        skipped_count: Enum.count(rows, &(&1.status == :skipped)),
        on_time_start_percent: percent_within(starts, tolerance),
        on_time_duration_percent: percent_within(durations, tolerance),
        largest_overrun: largest_overrun(rows),
        total_start_delay_seconds: Enum.reduce(starts, 0, &(max(&1 || 0, 0) + &2))
      }
    }
  end

  defp rows(%{status: :draft} = event, items, now) do
    starts = Map.new(Schedule.compute(event, items, now), &{&1.item_id, &1.planned_start})
    Enum.map(items, &row(&1, Map.fetch!(starts, &1.id), &1.planned_duration_seconds, now))
  end

  defp rows(_event, items, now) do
    Enum.map(items, &row(&1, &1.baseline_start_at, &1.baseline_duration_seconds, now))
  end

  defp row(item, baseline_start, baseline_duration, now) do
    finish = if item.status == :running, do: now, else: item.actual_ended_at
    actual_duration = difference(finish, item.actual_started_at)

    %{
      id: item.id,
      title: item.title,
      baseline_start_at: baseline_start,
      baseline_duration_seconds: baseline_duration,
      actual_started_at: item.actual_started_at,
      actual_ended_at: item.actual_ended_at,
      actual_duration_seconds: actual_duration,
      start_delta_seconds: difference(item.actual_started_at, baseline_start),
      duration_delta_seconds: variance(actual_duration, baseline_duration),
      status: item.status,
      run_note: item.run_note,
      added_while_live: item.added_while_live
    }
  end

  defp planned_total(rows) do
    baselines =
      for %{baseline_start_at: %DateTime{} = start, baseline_duration_seconds: duration} <- rows,
          is_integer(duration),
          do: {start, DateTime.add(start, duration)}

    case baselines do
      [] ->
        0

      ranges ->
        earliest = ranges |> Enum.map(&elem(&1, 0)) |> Enum.min(DateTime)
        latest = ranges |> Enum.map(&elem(&1, 1)) |> Enum.max(DateTime)
        DateTime.diff(latest, earliest)
    end
  end

  defp actual_end(%{status: :finished, finished_at: ended}, _now), do: ended
  defp actual_end(%{status: :live}, now), do: now
  defp actual_end(_event, _now), do: nil

  defp last_recorded_time(event, items) do
    times = Enum.flat_map(items, &[&1.actual_started_at, &1.actual_ended_at])

    [event.live_started_at, event.finished_at | times]
    |> Enum.reject(&is_nil/1)
    |> Enum.max(DateTime, fn -> event.starts_at end)
  end

  defp difference(%DateTime{} = left, %DateTime{} = right), do: DateTime.diff(left, right)
  defp difference(_left, _right), do: nil

  defp variance(left, right) when is_integer(left) and is_integer(right), do: left - right
  defp variance(_left, _right), do: nil

  defp percent_within(deltas, tolerance) do
    case Enum.reject(deltas, &is_nil/1) do
      [] -> nil
      values -> Float.round(Enum.count(values, &(abs(&1) <= tolerance)) * 100 / length(values), 1)
    end
  end

  defp largest_overrun(rows) do
    rows
    |> Enum.filter(fn %{duration_delta_seconds: delta} -> is_integer(delta) and delta > 0 end)
    |> Enum.max_by(& &1.duration_delta_seconds, fn -> nil end)
  end
end
