# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Reports.CalculatorTest do
  use ExUnit.Case, async: true

  alias Orchestr.Events.{Event, RundownItem}
  alias Orchestr.Reports.Calculator

  @start ~U[2026-11-26 02:00:00Z]

  test "finished report uses the baseline span and elapsed event time including breaks" do
    event = %Event{
      status: :finished,
      starts_at: @start,
      live_started_at: at(30),
      finished_at: at(330)
    }

    first =
      item(1, 0, 60, :done,
        actual_started_at: at(130),
        actual_ended_at: at(210),
        run_note: "Pemeriksaan audio"
      )

    skipped = item(2, 60, 120, :skipped)
    last = item(3, 180, 60, :done, actual_started_at: at(220), actual_ended_at: at(260))

    assert %{items: [opening, missed, closing], summary: summary} =
             Calculator.compute(event, [first, skipped, last])

    assert opening.start_delta_seconds == 130
    assert opening.duration_delta_seconds == 20
    assert opening.run_note == "Pemeriksaan audio"
    assert missed.actual_duration_seconds == nil
    assert missed.start_delta_seconds == nil
    assert closing.duration_delta_seconds == -20

    assert summary == %{
             planned_seconds: 240,
             actual_seconds: 300,
             delta_seconds: 60,
             done_count: 2,
             skipped_count: 1,
             on_time_start_percent: 50.0,
             on_time_duration_percent: 100.0,
             largest_overrun: opening,
             total_start_delay_seconds: 170
           }
  end

  test "running elapsed is provisional and frozen baseline survives duration edits and live additions" do
    event = %Event{status: :live, starts_at: @start, live_started_at: at(-20)}
    running = item(1, 0, 60, :running, actual_started_at: at(-10), planned_duration_seconds: 360)
    added = item(2, 120, 30, :pending, added_while_live: true)

    assert %{items: [first, second], summary: summary} =
             Calculator.compute(event, [running, added], now: at(100))

    assert first.actual_ended_at == nil
    assert first.actual_duration_seconds == 110
    assert first.duration_delta_seconds == 50
    assert first.start_delta_seconds == -10
    assert second.added_while_live
    assert second.baseline_start_at == at(120)
    assert summary.planned_seconds == 150
    assert summary.actual_seconds == 120
    assert summary.delta_seconds == -30
    assert summary.on_time_start_percent == 100.0
    assert summary.on_time_duration_percent == nil
    assert summary.done_count == 0
    assert summary.largest_overrun == first
    assert summary.total_start_delay_seconds == 0
    assert Calculator.compute(event, [running, added]).summary.actual_seconds == 10
    assert Calculator.compute(event, [running, added], now: at(-60)).summary.actual_seconds == 10
  end

  test "draft, empty and all-skipped show no rates without observations" do
    draft = %Event{status: :draft, starts_at: @start}
    items = [%RundownItem{id: "first", position: 1, planned_duration_seconds: 60}]

    assert %{items: [first], summary: summary} = Calculator.compute(draft, items)
    assert first.baseline_start_at == @start
    assert first.baseline_duration_seconds == 60
    assert summary.planned_seconds == 60
    assert summary.actual_seconds == nil
    assert summary.delta_seconds == nil
    assert Calculator.compute(draft, []).summary.planned_seconds == 0

    event = %{draft | status: :finished, live_started_at: at(0), finished_at: at(45)}
    skipped = Calculator.compute(event, [item(1, 0, 60, :skipped)]).summary
    assert skipped.actual_seconds == 45
    assert skipped.planned_seconds == 60
    assert skipped.delta_seconds == -15
    assert skipped.skipped_count == 1

    for no_observation <- [summary, skipped] do
      assert no_observation.on_time_start_percent == nil
      assert no_observation.on_time_duration_percent == nil
      assert no_observation.largest_overrun == nil
      assert no_observation.done_count == 0
    end
  end

  test "tolerance is absolute, inclusive and configurable" do
    event = %Event{
      starts_at: @start,
      status: :finished,
      live_started_at: at(-60),
      finished_at: at(282)
    }

    early = item(1, 0, 120, :done, actual_started_at: at(-60), actual_ended_at: at(0))
    late = item(2, 120, 40, :done, actual_started_at: at(181), actual_ended_at: at(282))

    standard = Calculator.compute(event, [early, late]).summary
    custom = Calculator.compute(event, [early, late], tolerance_seconds: 61).summary
    assert standard.on_time_start_percent == 50.0
    assert standard.on_time_duration_percent == 50.0
    assert custom.on_time_start_percent == 100.0
    assert custom.on_time_duration_percent == 100.0
    assert standard.total_start_delay_seconds == 61
  end

  defp item(position, baseline_start, baseline_duration, status, attrs \\ []) do
    baseline = %RundownItem{
      id: Integer.to_string(position),
      position: position,
      title: "Agenda #{position}",
      status: status,
      planned_duration_seconds: baseline_duration,
      baseline_start_at: at(baseline_start),
      baseline_duration_seconds: baseline_duration
    }

    struct!(baseline, attrs)
  end

  defp at(seconds), do: DateTime.add(@start, seconds)
end
