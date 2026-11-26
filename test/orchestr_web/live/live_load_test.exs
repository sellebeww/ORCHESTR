# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.LiveLoadTest do
  use OrchestrWeb.ConnCase, async: false

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures
  import Phoenix.LiveViewTest

  alias Orchestr.Events
  alias Orchestr.Events.Registry, as: EventRegistry

  @clients 50
  @limit_ms 1000

  @tag :slow
  test "fifty crew clients render every control revision and converge after a supervised restart" do
    owner = user_fixture()
    controller = user_fixture()
    event = event_fixture(owner)
    member_fixture(event, controller, :controller)
    items = for index <- 1..3, do: add_item_fixture(owner, event, %{title: "Agenda #{index}"})
    assert {:ok, _rev} = Events.run(event.id, controller, :start_event)

    assert {:ok, token} =
             Events.run(event.id, owner, {:create_crew_link, %{view_role: :panggung}})

    assert {:ok, grant} = Events.crew_grant(token)

    entry = get(build_conn(), ~p"/c/#{token}")
    browser = entry |> recycle() |> post(~p"/c/name/#{grant.link_id}", name: "Kru audit")
    path = redirected_to(browser)

    clients =
      for _ <- 1..@clients do
        assert {:ok, client, _html} = live(recycle(browser), path)
        client
      end

    for client <- clients, do: assert(has_element?(client, "#connection-status"))

    latencies = Enum.flat_map(items, &measure_item(event.id, controller, &1.id, clients))
    IO.puts("50 LiveViewTest clients, update latencies (ms): #{Enum.join(latencies, ", ")}")
    assert Enum.all?(latencies, &(&1 < @limit_ms))

    assert {:ok, %{rev: rev}} = Events.view(event.id, grant)
    [{server, _value}] = Registry.lookup(EventRegistry, event.id)
    Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.topic(event.id))
    reference = Process.monitor(server)
    Process.exit(server, :kill)
    assert_receive {:DOWN, ^reference, :process, ^server, :killed}, @limit_ms
    assert_receive {:event_changed, %{kind: :recovered, rev: ^rev}}, @limit_ms

    for result <- parallel(1..@clients, fn _ -> Events.view(event.id, grant) end) do
      assert {:ok, {:ok, %{rev: ^rev}}} = result
    end

    assert [{replacement, _value}] = Registry.lookup(EventRegistry, event.id)
    refute replacement == server
  end

  defp measure_item(event_id, controller, item_id, clients) do
    assert {:ok, %{rev: rev}} = Events.view(event_id, controller)

    [
      measure(event_id, controller, {:start_item, item_id}, [expected_rev: rev], clients),
      measure(event_id, controller, {:finish_item, item_id}, [], clients)
    ]
  end

  defp measure(id, controller, command, options, clients) do
    start = System.monotonic_time(:millisecond)
    assert {:ok, rev} = Events.run(id, controller, command, options)
    selector = "#connection-status[data-rev='#{rev}']"

    for result <- parallel(clients, &await_revision(&1, selector, start + @limit_ms)) do
      assert {:ok, true} = result
    end

    System.monotonic_time(:millisecond) - start
  end

  defp await_revision(client, selector, deadline) do
    cond do
      has_element?(client, selector) -> true
      System.monotonic_time(:millisecond) >= deadline -> false
      true -> await_revision(client, selector, deadline)
    end
  end

  defp parallel(inputs, callback) do
    Task.async_stream(inputs, callback,
      max_concurrency: @clients,
      timeout: @limit_ms,
      ordered: false
    )
  end
end
