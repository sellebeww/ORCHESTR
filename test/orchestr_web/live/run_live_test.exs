# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.RunLiveTest do
  use OrchestrWeb.ConnCase, async: false

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures
  import Phoenix.LiveViewTest

  alias Orchestr.Events
  alias Orchestr.Events.Schedule
  alias OrchestrWeb.EventComponents

  @start ~U[2026-11-26 02:00:00.000000Z]

  setup :register_and_log_in_user

  test "two panels and the editor receive realtime commands and show the calculated projection",
       %{conn: conn, user: owner} do
    clock = start_supervised!({Agent, fn -> @start end})
    prior_clock = Application.fetch_env(:orchestr, :clock)
    Application.put_env(:orchestr, :clock, fn -> Agent.get(clock, & &1) end)
    on_exit(fn -> restore_clock(prior_clock) end)
    event = event_fixture(owner)
    first = add_item_fixture(owner, event, %{title: "Pembukaan"})
    second = add_item_fixture(owner, event, %{title: "Penutupan"})

    {:ok, left, _html} = live(conn, ~p"/events/#{event.id}/run")
    {:ok, right, _html} = live(conn, ~p"/events/#{event.id}/run")
    {:ok, editor, _html} = live(conn, ~p"/events/#{event.id}")

    click(left, "start_event")
    assert has_element?(right, ".event-status", "Berlangsung")
    assert has_element?(editor, ".event-status", "Berlangsung")

    Agent.update(clock, fn _ -> DateTime.add(@start, 130) end)
    click(left, "start_item")

    assert has_element?(right, "#countdown-#{first.id}[phx-hook=Countdown] [aria-live=off]")
    assert has_element?(right, "#run-item-#{second.id} [data-delay-seconds='130']", "+02:10")
    assert {:ok, view} = Events.view(event.id, owner)
    [_, projected] = Schedule.compute(view.event, view.items, view.server_now)
    local = EventComponents.local_time(projected.projected_start, view.event.timezone, "%H:%M:%S")
    assert has_element?(right, "#run-item-#{second.id} time", local)

    assert render_submit(form(left, "#finish-item-form", %{"note" => "Selesai tanpa kendala"})) =~
             "Selesai tanpa kendala"

    assert has_element?(right, "#run-item-#{first.id}", "Selesai tanpa kendala")
    click(left, "skip_item")
    assert has_element?(right, "#run-item-#{second.id} .event-status", "Dilewati")
    click(left, "undo_last")
    assert has_element?(right, "#run-item-#{second.id} .event-status", "Menunggu")

    assert has_element?(left, "[phx-value-action=finish_event][data-confirm]")
    click(left, "finish_event")
    assert has_element?(right, ".event-heading .event-status", "Berakhir")
    refute has_element?(right, "[phx-value-action=start_item]")
  end

  test "resync reads the missed revision after an update was withheld", %{conn: conn, user: owner} do
    event = event_fixture(owner)
    add_item_fixture(owner, event)
    {:ok, view, _html} = live(conn, ~p"/events/#{event.id}/run")

    assert has_element?(view, "#connection-status[role=status][phx-hook=LastSync][data-rev='1']")

    assert has_element?(
             view,
             "#connection-status[phx-connected][phx-disconnected] [data-last-sync]"
           )

    assert has_element?(view, "a[href='/events/#{event.id}/print']", "Cetak")
    assert has_element?(view, "a[download][href='/events/#{event.id}/snapshot.html']")

    :sys.replace_state(view.pid, fn state ->
      Phoenix.PubSub.unsubscribe(Orchestr.PubSub, Events.topic(event.id))
      state
    end)

    assert {:ok, 2} = Events.run(event.id, owner, :start_event)
    assert has_element?(view, ".event-heading .event-status", "Draf")
    assert has_element?(view, "#connection-status[data-rev='1']")

    {:ok, reconnected, _} = live(conn, ~p"/events/#{event.id}/run")
    assert has_element?(reconnected, "#connection-status[data-rev='2']")

    send(view.pid, :event_resync)
    :sys.get_state(view.pid)
    assert has_element?(view, ".event-heading .event-status", "Berlangsung")
    assert has_element?(view, "#connection-status[data-rev='2']")
  end

  test "keeps the panel private and rejects stale or forged control events", %{
    conn: conn,
    user: owner
  } do
    event = event_fixture(owner)
    add_item_fixture(owner, event)
    other = event_fixture(user_fixture())

    assert {:error, {:redirect, %{to: "/events"}}} = live(conn, ~p"/events/#{other.id}/run")
    {:ok, view, _html} = live(conn, ~p"/events/#{event.id}/run")

    assert render_click(view, "command", %{"action" => "start_event", "rev" => "0"}) =~
             "Rundown sudah berubah"

    assert render_click(view, "command", %{"action" => "update_event", "rev" => "1"}) =~
             "Permintaan kendali tidak valid"

    assert has_element?(view, ".event-heading .event-status", "Draf")
  end

  defp click(view, action), do: render_click(element(view, "[phx-value-action=#{action}]"))
  defp restore_clock({:ok, prior}), do: Application.put_env(:orchestr, :clock, prior)
  defp restore_clock(:error), do: Application.delete_env(:orchestr, :clock)
end
