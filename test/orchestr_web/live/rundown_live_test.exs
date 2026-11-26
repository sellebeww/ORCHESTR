# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.RundownLiveTest do
  use OrchestrWeb.ConnCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures
  import Phoenix.LiveViewTest

  alias Orchestr.Events

  setup :register_and_log_in_user

  test "creates an event and builds an eight-item rundown", %{conn: conn, user: owner} do
    {:ok, index, _html} = live(conn, ~p"/events")
    assert has_element?(index, "main p", "Belum ada acara")

    {:ok, page, _html} = live(conn, ~p"/events/new")

    result =
      render_submit(
        form(page, "#event-form",
          event: %{
            name: "Festival kampus",
            local_start: "2026-11-26T09:00",
            timezone: "Asia/Jakarta",
            venue: "Aula"
          }
        )
      )

    [event] = Events.list_events_for(owner)
    {:ok, view, html} = follow_redirect(result, conn, ~p"/events/#{event.id}")
    assert html =~ "Festival kampus"
    assert html =~ "Draf"
    assert html =~ "26-11-2026, 09:00:00"
    assert html =~ "Aula"

    for index <- 1..8 do
      assert add(view, "Item #{index}") =~ "Rundown diperbarui"
    end

    assert has_element?(view, "#rundown-items li:nth-child(8) h3", "Item 8")
    assert has_element?(view, ".rundown-summary", "09:08:00")
    assert %{rev: 8, items: items} = Events.get_event_for!(owner, event.id)
    assert Enum.map(items, & &1.position) == Enum.to_list(1..8)
  end

  test "edits all item fields, reorders and deletes with revision checks", %{
    conn: conn,
    user: owner
  } do
    event = event_fixture(owner)
    first = add_item_fixture(owner, event, %{title: "A"})
    second = add_item_fixture(owner, event, %{title: "B"})
    {:ok, view, _html} = live(conn, ~p"/events/#{event.id}")

    render_click(element(view, "#item-#{first.id} button[phx-click=edit_item]"))

    edit =
      form(view, "#edit-item-form", %{
        "item" => %{
          "title" => "Pembukaan resmi",
          "duration_minutes" => 2,
          "duration_seconds" => 15,
          "person_in_charge" => "Nadia",
          "notes" => "Siapkan panggung",
          "audiences" => ["panggung"],
          "role_notes" => %{"panggung" => "Siapkan mikrofon"}
        }
      })

    assert render_submit(edit) =~ "Pembukaan resmi"

    assert %{rev: 3, items: [changed, _]} = Events.get_event_for!(owner, event.id)
    assert changed.title == "Pembukaan resmi"
    assert changed.planned_duration_seconds == 135
    assert changed.person_in_charge == "Nadia"
    assert changed.notes == "Siapkan panggung"
    assert changed.role_notes == %{"panggung" => "Siapkan mikrofon"}
    assert changed.audiences == [:panggung]

    render_click(element(view, "#item-#{second.id} button[phx-value-direction=up]"))
    assert has_element?(view, "#rundown-items li:first-child h3", "1. B")
    assert has_element?(view, "#item-#{first.id} button[data-confirm]")

    render_click(element(view, "#item-#{first.id} button[phx-click=delete_item]"))
    refute has_element?(view, "#item-#{first.id}")
    assert %{rev: 5, items: [%{id: id, position: 1}]} = Events.get_event_for!(owner, event.id)
    assert id == second.id
  end

  test "refreshes expired forms and rejects a forged delete for a locked item", %{
    conn: conn,
    user: owner
  } do
    event = event_fixture(owner)
    {:ok, view, _html} = live(conn, ~p"/events/#{event.id}")
    item = add_item_fixture(owner, event, %{title: "Dari tab lain"})

    stale = %{
      "item" => %{"title" => "Usang", "duration_minutes" => "1", "duration_seconds" => "0"},
      "expected_rev" => "0"
    }

    assert render_submit(view, "add_item", stale) =~ "Rundown sudah berubah"
    assert has_element?(view, "#item-#{item.id} h3", "Dari tab lain")
    assert %{rev: 1, items: [_]} = Events.get_event_for!(owner, event.id)

    Orchestr.Repo.update!(Ecto.Changeset.change(item, status: :skipped))

    assert render_click(view, "delete_item", %{"id" => item.id, "rev" => "1"}) =~
             "Perubahan ini tidak dapat disimpan"

    assert %{rev: 1, items: [%{status: :skipped}]} = Events.get_event_for!(owner, event.id)
  end

  test "redirects a non-owner and hides the event from their list", %{conn: conn} do
    event = event_fixture(user_fixture(), %{name: "Acara rahasia"})
    {:ok, view, _html} = live(conn, ~p"/events")
    refute has_element?(view, "#event-#{event.id}")
    assert {:error, {:redirect, %{to: "/events"}}} = live(conn, ~p"/events/#{event.id}")
    assert {:error, {:redirect, %{to: "/events"}}} = live(conn, ~p"/events/invalid")
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(build_conn(), ~p"/events")
  end

  defp add(view, title) do
    render_submit(
      form(view, "#add-item-form",
        item: %{title: title, duration_minutes: 1, duration_seconds: 0}
      )
    )
  end
end
