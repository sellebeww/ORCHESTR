# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.DashboardQueryTest do
  use Orchestr.DataCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Events

  test "event listing and editor snapshot use one query regardless of row count" do
    owner = user_fixture()
    other = user_fixture()
    event = event_fixture(owner)
    event_fixture(other, %{name: "Another account"})

    assert {[single], 1} = measure_queries(fn -> Events.list_events_for(owner) end)
    assert single.id == event.id
    assert {%{items: []}, 1} = measure_queries(fn -> Events.get_event_for!(owner, event.id) end)

    for index <- 1..8 do
      event_fixture(owner, %{name: "Acara #{index}"})
      add_item_fixture(owner, event, %{title: "Mata acara #{index}"})
    end

    assert {listing, 1} = measure_queries(fn -> Events.list_events_for(owner) end)
    assert length(listing) == 9

    assert {%{items: items}, 1} =
             measure_queries(fn -> Events.get_event_for!(owner, event.id) end)

    assert Enum.map(items, & &1.position) == Enum.to_list(1..8)
  end

  defp measure_queries(query) do
    ref = make_ref()
    :telemetry.attach(ref, [:orchestr, :repo, :query], &__MODULE__.record_query/4, {self(), ref})

    try do
      {query.(), count_queries(ref, 0)}
    after
      :telemetry.detach(ref)
    end
  end

  @doc false
  def record_query(_event, _measurements, _metadata, {pid, ref}) do
    if pid == self(), do: send(pid, {:observed_query, ref})
  end

  defp count_queries(ref, count) do
    receive do
      {:observed_query, ^ref} -> count_queries(ref, count + 1)
    after
      0 -> count
    end
  end
end
