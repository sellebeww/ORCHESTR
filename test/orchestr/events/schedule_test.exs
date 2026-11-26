# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.ScheduleTest do
  use ExUnit.Case, async: true

  alias Orchestr.Events.{Event, RundownItem, Schedule}

  @base ~U[2026-11-26 02:00:00.000000Z]

  test "matches a hand-calculated schedule for four statuses" do
    event = %Event{status: :live, starts_at: @base}

    items = [
      item(1, :skipped, 20),
      %{item(2, :done, 80) | actual_started_at: at(10), actual_ended_at: at(90)},
      %{item(3, :running, 60) | actual_started_at: at(90)},
      item(4, :pending, 40)
    ]

    rows = Schedule.compute(event, Enum.reverse(items), at(180))

    # Seconds since planned start: row, planned start/end, projected start/end, delay, overrun.
    expected = [
      {1, 0, 20, 0, 0, 0, 0},
      {2, 20, 100, 10, 90, -10, 0},
      {3, 100, 160, 90, 180, -10, 30},
      {4, 160, 200, 180, 220, 20, 0}
    ]

    assert Enum.map(rows, &as_offsets/1) == expected
    assert Schedule.event_delay_seconds(event, rows) == 20
    finished = %{event | status: :finished, finished_at: at(235)}
    assert Schedule.event_delay_seconds(finished, rows) == 35
  end

  test "handles empty rundown and delay while waiting for the first pending item" do
    event = %Event{status: :live, starts_at: @base}
    assert [] == Schedule.compute(event, [], at(40))
    assert Schedule.planned_end(event, []) == @base
    assert Schedule.event_delay_seconds(event, []) == 0

    items = [item(1, :skipped, 40), item(2, :pending, 50), item(3, :pending, 60)]
    rows = Schedule.compute(event, items, at(55))

    assert Enum.map(rows, &as_offsets/1) == [
             {1, 0, 40, 0, 0, 0, 0},
             {2, 40, 90, 55, 105, 15, 0},
             {3, 90, 150, 105, 165, 15, 0}
           ]

    [first] = Schedule.compute(event, [item(1, :pending, 60)], at(-60))
    assert first.projected_start == @base
  end

  test "draft ignores wall-clock drift and includes every planned duration" do
    event = %Event{status: :draft, starts_at: @base}
    rows = Schedule.compute(event, [item(1, :pending, 25), item(2, :pending, 35)], at(500))
    assert Enum.map(rows, &as_offsets/1) == [{1, 0, 25, 0, 25, 0, 0}, {2, 25, 60, 25, 60, 0, 0}]
    assert Schedule.planned_end(event, rows) == at(60)
  end

  defp item(position, status, duration) do
    %RundownItem{
      id: position,
      position: position,
      status: status,
      planned_duration_seconds: duration
    }
  end

  defp at(seconds), do: DateTime.add(@base, seconds)

  defp as_offsets(row) do
    {row.item_id, DateTime.diff(row.planned_start, @base), DateTime.diff(row.planned_end, @base),
     DateTime.diff(row.projected_start, @base), DateTime.diff(row.projected_end, @base),
     row.delay_seconds, row.overrun_seconds}
  end
end
