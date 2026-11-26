# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Reports.QueryTest do
  use Orchestr.DataCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Events
  alias Orchestr.Events.Registry, as: EventRegistry
  alias Orchestr.Reports

  test "report reads use a fixed number of database queries at cold and warm start" do
    owner = user_fixture()
    small = event_fixture(owner)
    large = event_fixture(owner)

    add_item_fixture(owner, small)

    for index <- 1..25 do
      add_item_fixture(owner, large, %{title: "Agenda #{index}"})
    end

    for event <- [small, large] do
      [{pid, _value}] = Registry.lookup(EventRegistry, event.id)
      GenServer.stop(pid)
    end

    assert {{:ok, %{items: [_]}}, cold_queries} =
             measure(fn -> Reports.fetch(small.id, owner) end)

    assert cold_queries > 0

    assert {{:ok, %{items: items}}, ^cold_queries} =
             measure(fn -> Reports.fetch(large.id, owner) end)

    assert length(items) == 25

    for event <- [small, large] do
      assert {{:ok, _report}, 0} = measure(fn -> Reports.fetch(event.id, owner) end)

      assert {:ok, token} =
               Events.run(event.id, owner, {:create_crew_link, %{view_role: :panggung}})

      assert {:ok, grant} = Events.crew_grant(token)
      assert {{:ok, %{view_role: :panggung}}, 0} = measure(fn -> Events.view(event.id, grant) end)
    end
  end

  defp measure(fetch) do
    ref = make_ref()
    :telemetry.attach(ref, [:orchestr, :repo, :query], &__MODULE__.query/4, {self(), ref})

    try do
      {fetch.(), count(ref, 0)}
    after
      :telemetry.detach(ref)
    end
  end

  @doc false
  def query(_event, _measurements, _metadata, {caller, ref}) do
    if caller == self() or caller in Process.get(:"$callers", []) do
      send(caller, {:report_query, ref})
    end
  end

  defp count(ref, total) do
    receive do
      {:report_query, ^ref} -> count(ref, total + 1)
    after
      0 -> total
    end
  end
end
