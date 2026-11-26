# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Reports.CalculatorPropertyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Orchestr.Events.{Event, RundownItem}
  alias Orchestr.Reports.Calculator

  @start ~U[2026-11-26 02:00:00Z]

  property "event variance reconciles item variances and breaks, and rates and order are valid" do
    check all(
            metrics <-
              list_of({integer(10..3600), integer(0..3600), integer(0..200)}, min_length: 1),
            max_runs: 1000
          ) do
      {items, {_plan_end, actual_end}} =
        metrics
        |> Enum.with_index(1)
        |> Enum.map_reduce({0, 0}, fn {{plan, duration, gap}, index}, {baseline, cursor} ->
          started = cursor + gap
          ended = started + duration

          item = %RundownItem{
            id: Integer.to_string(index),
            position: index,
            status: :done,
            baseline_start_at: at(baseline),
            baseline_duration_seconds: plan,
            actual_started_at: at(started),
            actual_ended_at: at(ended)
          }

          {item, {baseline + plan, ended}}
        end)

      event = %Event{
        status: :finished,
        starts_at: @start,
        live_started_at: @start,
        finished_at: at(actual_end)
      }

      input = Enum.reverse(items)
      report = Calculator.compute(event, input)
      variance = Enum.sum_by(report.items, & &1.duration_delta_seconds)
      breaks = Enum.sum_by(metrics, &elem(&1, 2))

      assert report.summary.delta_seconds == variance + breaks

      assert report.summary.on_time_start_percent >= 0 and
               report.summary.on_time_start_percent <= 100

      assert report.summary.on_time_duration_percent >= 0 and
               report.summary.on_time_duration_percent <= 100

      assert Enum.map(report.items, & &1.id) == Enum.map(input, & &1.id)
    end
  end

  defp at(seconds), do: DateTime.add(@start, seconds)
end
