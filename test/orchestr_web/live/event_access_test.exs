# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.EventAccessTest do
  use OrchestrWeb.ConnCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures
  import Phoenix.LiveViewTest

  alias Orchestr.Events

  test "owner, controller and editor see only their server-authorized controls" do
    owner = user_fixture()
    controller = user_fixture()
    editor = user_fixture()
    event = event_fixture(owner)
    member_fixture(event, controller, :controller)
    member_fixture(event, editor, :editor)
    item = add_item_fixture(owner, event)

    owner_conn = log_in_user(build_conn(), owner)
    control_conn = log_in_user(build_conn(), controller)
    editor_conn = log_in_user(build_conn(), editor)

    paths = [
      ~p"/events/#{event.id}",
      ~p"/events/#{event.id}/run",
      ~p"/events/#{event.id}/settings"
    ]

    [editor_path, run_path, settings_path] = paths

    {:ok, _owner_editor, _} = live(owner_conn, editor_path)
    {:ok, _owner_run, _} = live(owner_conn, run_path)
    {:ok, _settings, _} = live(owner_conn, settings_path)
    {:ok, controller_editor, _} = live(control_conn, editor_path)
    {:ok, controller_run, _} = live(control_conn, run_path)
    {:ok, editor_view, _} = live(editor_conn, editor_path)
    {:ok, editor_run, _} = live(editor_conn, run_path)
    assert {:error, {:redirect, %{to: "/events"}}} = live(control_conn, settings_path)
    assert {:error, {:redirect, %{to: "/events"}}} = live(editor_conn, settings_path)

    refute has_element?(controller_editor, "#add-item-form")
    assert has_element?(controller_run, "[phx-value-action=start_event]")
    assert has_element?(editor_view, "#add-item-form")
    refute has_element?(editor_run, "[phx-value-action=start_event]")

    forbidden = %{
      "item" => %{"title" => "Forged", "duration_minutes" => "1", "duration_seconds" => "0"},
      "expected_rev" => "1"
    }

    assert render_submit(controller_editor, "add_item", forbidden) =~
             "Perubahan ini tidak dapat disimpan"

    assert {:ok, %{rev: 1}} = Events.view(event.id, owner)
    render_click(element(controller_run, "[phx-value-action=start_event]"))

    payload = %{"action" => "start_item", "id" => item.id, "rev" => "2"}
    assert render_click(editor_run, "command", payload) =~ "Aksi ini tidak dapat dijalankan"
    assert {:ok, %{rev: 2, items: [%{status: :pending}]}} = Events.view(event.id, owner)
    render_click(element(controller_run, "[phx-value-action=start_item]"))
    assert has_element?(controller_editor, "#item-#{item.id} [phx-click=edit_item]")
    refute has_element?(controller_run, "[phx-value-action=finish_event]")
    assert has_element?(editor_run, "#running-title")
    refute has_element?(editor_run, "#finish-item-form")
  end

  test "an outsider and an event-A member cannot open any event-B route" do
    owner = user_fixture()
    other = user_fixture()
    event_a = event_fixture(owner)
    event_b = event_fixture(owner)
    member_fixture(event_a, other, :editor)
    conn = log_in_user(build_conn(), other)

    for base <- [event_b.id, Ecto.UUID.generate()],
        path <- [~p"/events/#{base}", ~p"/events/#{base}/run", ~p"/events/#{base}/settings"] do
      assert {:error, {:redirect, %{to: "/events"}}} = live(conn, path)
    end

    {:ok, listing, _} = live(conn, ~p"/events")
    assert has_element?(listing, "#event-#{event_a.id}")
    refute has_element?(listing, "#event-#{event_b.id}")
  end
end
