# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.SchedulePropertyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Orchestr.Events.{Event, RundownItem, Schedule}

  @base ~U[2026-11-26 02:00:00.000000Z]
  @event %Event{status: :live, starts_at: @base}

  property "pending duration equals plan and non-skipped starts are non-decreasing" do
    check all({items, now} <- active_rundowns(), max_runs: 1000) do
      rows = Schedule.compute(@event, Enum.reverse(items), now)

      for {item, row} <- Enum.zip(items, rows), item.status == :pending do
        assert DateTime.diff(row.projected_end, row.projected_start) ==
                 item.planned_duration_seconds
      end

      rows
      |> Enum.reject(&(&1.status == :skipped))
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.each(fn [left, right] ->
        refute DateTime.after?(left.projected_start, right.projected_start)
      end)
    end
  end

  property "adding overrun shifts every subsequent pending start by the same number of seconds" do
    check all({items, now} <- active_rundowns(), shift <- integer(1..3600), max_runs: 1000) do
      before = Schedule.compute(@event, items, now)
      after_shift = Schedule.compute(@event, items, DateTime.add(now, shift))

      for {left, right} <- Enum.zip(before, after_shift), left.status == :pending do
        assert DateTime.diff(right.projected_start, left.projected_start) == shift
      end
    end
  end

  property "a skipped item takes zero time and changes no other projection" do
    check all({items, now} <- active_rundowns(), duration <- integer(10..43_200), max_runs: 1000) do
      skipped = item(0, :skipped, duration)
      [first | after_skip] = Schedule.compute(@event, [skipped | items], now)
      assert first.projected_start == first.projected_end
      assert projections(after_skip) == projections(Schedule.compute(@event, items, now))
    end
  end

  property "time passing changes nothing after all items have settled or while still draft" do
    check all(
            {items, now} <- active_rundowns(),
            advance <- integer(1..3600),
            draft? <- boolean(),
            max_runs: 1000
          ) do
      {event, items} =
        if draft? do
          {%{@event | status: :draft}, Enum.map(items, &%{&1 | status: :pending})}
        else
          {@event, Enum.filter(items, &(&1.status in [:done, :skipped]))}
        end

      assert Schedule.compute(event, items, now) ==
               Schedule.compute(event, items, DateTime.add(now, advance))
    end
  end

  defp active_rundowns do
    gen all(
          finished <-
            list_of(tuple({integer(10..3600), integer(0..3600), boolean()}), max_length: 7),
          running_duration <- integer(10..3600),
          waiting <- list_of(integer(10..43_200), min_length: 1, max_length: 7),
          overrun <- integer(0..3600)
        ) do
      {prefix, cursor} =
        finished
        |> Enum.with_index(1)
        |> Enum.map_reduce(@base, fn {{planned, elapsed, skipped?}, position}, cursor ->
          if skipped? do
            {item(position, :skipped, planned), cursor}
          else
            ended_at = DateTime.add(cursor, elapsed)

            done = %{
              item(position, :done, planned)
              | actual_started_at: cursor,
                actual_ended_at: ended_at
            }

            {done, ended_at}
          end
        end)

      run_position = length(prefix) + 1
      running = %{item(run_position, :running, running_duration) | actual_started_at: cursor}

      pending =
        waiting
        |> Enum.with_index(run_position + 1)
        |> Enum.map(fn {duration, pos} -> item(pos, :pending, duration) end)

      {prefix ++ [running | pending], DateTime.add(cursor, running_duration + overrun)}
    end
  end

  defp item(position, status, duration) do
    %RundownItem{
      id: position,
      position: position,
      status: status,
      planned_duration_seconds: duration
    }
  end

  defp projections(rows), do: Enum.map(rows, &{&1.item_id, &1.projected_start, &1.projected_end})
end
