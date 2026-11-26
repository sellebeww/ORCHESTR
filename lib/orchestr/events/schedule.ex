# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.Schedule do
  @moduledoc "Computes planned and projected rundown times without I/O."

  alias Orchestr.Events.{Event, RundownItem}

  defmodule Row do
    @moduledoc "Planned and projected times for one item."

    @enforce_keys [
      :item_id,
      :status,
      :planned_start,
      :planned_end,
      :projected_start,
      :projected_end,
      :delay_seconds,
      :overrun_seconds
    ]
    defstruct @enforce_keys

    @type t :: %__MODULE__{}
  end

  @doc "Returns one schedule row per item, ordered by position."
  @spec compute(Event.t(), [RundownItem.t()], DateTime.t()) :: [Row.t()]
  def compute(event, items, now) do
    running? = Enum.any?(items, &(&1.status == :running))

    {rows, _cursor} =
      items
      |> Enum.sort_by(& &1.position)
      |> Enum.map_reduce({event.starts_at, nil}, fn item, {planned_start, cursor} ->
        planned_end = DateTime.add(planned_start, item.planned_duration_seconds, :second)

        {start_at, end_at, overrun, cursor} =
          if event.status == :draft do
            {planned_start, planned_end, 0, planned_end}
          else
            project(item, cursor, event, now, running?)
          end

        row = %Row{
          item_id: item.id,
          status: item.status,
          planned_start: planned_start,
          planned_end: planned_end,
          projected_start: start_at,
          projected_end: end_at,
          delay_seconds: DateTime.diff(start_at, planned_start),
          overrun_seconds: overrun
        }

        {row, {planned_end, cursor}}
      end)

    rows
  end

  @doc "Returns the scheduled end, which equals the event start for an empty rundown."
  @spec planned_end(Event.t(), [Row.t()]) :: DateTime.t()
  def planned_end(event, rows) do
    case List.last(rows) do
      nil -> event.starts_at
      row -> row.planned_end
    end
  end

  @doc "Returns the difference in seconds between the event's projected and planned end."
  @spec event_delay_seconds(Event.t(), [Row.t()]) :: integer()
  def event_delay_seconds(_event, []), do: 0

  def event_delay_seconds(%{status: :finished, finished_at: %DateTime{} = ended_at} = event, rows) do
    DateTime.diff(ended_at, planned_end(event, rows))
  end

  def event_delay_seconds(event, rows) do
    case rows |> Enum.reverse() |> Enum.find(&(&1.status != :skipped)) do
      nil -> 0
      row -> DateTime.diff(row.projected_end, planned_end(event, rows))
    end
  end

  defp project(%{status: :done} = item, _cursor, _event, _now, _running?) do
    {item.actual_started_at, item.actual_ended_at, 0, item.actual_ended_at}
  end

  defp project(%{status: :running} = item, _cursor, _event, now, _running?) do
    target = DateTime.add(item.actual_started_at, item.planned_duration_seconds, :second)
    end_at = later(target, now)
    {item.actual_started_at, end_at, max(0, DateTime.diff(now, target)), end_at}
  end

  defp project(%{status: :skipped}, cursor, event, _now, _running?) do
    at = cursor || event.starts_at
    {at, at, 0, cursor}
  end

  defp project(%{status: :pending} = item, cursor, event, now, running?) do
    base = cursor || event.starts_at
    start_at = if event.status == :live and not running?, do: later(base, now), else: base
    end_at = DateTime.add(start_at, item.planned_duration_seconds, :second)
    {start_at, end_at, 0, end_at}
  end

  defp later(left, right), do: if(DateTime.after?(left, right), do: left, else: right)
end
