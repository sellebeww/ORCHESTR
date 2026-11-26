# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.ReportLiveTest do
  use OrchestrWeb.ConnCase, async: false

  import Ecto.Query
  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures
  import Phoenix.LiveViewTest

  alias Orchestr.{Events, Repo, Reports}
  alias Orchestr.Events.RunLog

  @start ~U[2026-11-26 02:00:00.000000Z]

  setup :register_and_log_in_user

  setup do
    clock = start_supervised!({Agent, fn -> @start end})
    prior = Application.fetch_env(:orchestr, :clock)
    Application.put_env(:orchestr, :clock, fn -> Agent.get(clock, & &1) end)
    on_exit(fn -> restore_clock(prior) end)
    %{clock: clock}
  end

  test "live and final reports match effective logs across an undone handoff, edits and skips", %{
    conn: conn,
    user: owner,
    clock: clock
  } do
    event = event_fixture(owner, %{venue: "Aula Kampus"})
    first = add_item_fixture(owner, event, %{title: "Pembukaan"})
    deleted = add_item_fixture(owner, event, %{title: "Agenda dibatalkan"})

    skipped =
      add_item_fixture(owner, event, %{title: "Tanya jawab", planned_duration_seconds: 50})

    {:ok, view, html} = live(conn, ~p"/events/#{event.id}/report")
    assert html =~ "Laporan sementara"
    assert html =~ "Belum ada waktu mulai aktual"
    assert html =~ "Aula Kampus"
    assert has_element?(view, "button[phx-click*='orchestr:print']")
    assert has_element?(view, "a[download][href='/events/#{event.id}/report.csv']")

    advance(clock, 10)
    run(event, owner, :start_event)
    advance(clock, 130)
    run(event, owner, {:start_item, first.id})
    run(event, owner, {:update_item, first.id, %{planned_duration_seconds: 180}})

    advance(clock, 200)
    run(event, owner, {:start_item, deleted.id})
    advance(clock, 210)
    run(event, owner, :undo_last)
    run(event, owner, {:delete_item, deleted.id})

    send(view.pid, :event_resync)
    :sys.get_state(view.pid)
    assert has_element?(view, "#report-item-#{first.id}", "Durasi 01:20")
    assert has_element?(view, "#report-item-#{first.id}", "+02:10")
    assert has_element?(view, "#report-item-#{first.id}", "Sementara")
    assert has_element?(view, "#report-item-#{first.id}", "Durasi 01:00")
    assert has_element?(view, ".report-start-bar rect")

    advance(clock, 225)
    run(event, owner, {:finish_item, first.id, "Cek audio"})
    advance(clock, 230)
    run(event, owner, {:skip_item, skipped.id})

    added =
      add_item_fixture(owner, event, %{title: "Penutup tambahan", planned_duration_seconds: 30})

    advance(clock, 240)
    run(event, owner, {:start_item, added.id})
    advance(clock, 290)
    run(event, owner, :finish_event)

    inspect_final_report(event, owner, [first, skipped, added], deleted)
    refute has_element?(view, ".report-heading", "Laporan sementara")
    assert has_element?(view, "#report-item-#{added.id}", "Ditambahkan saat acara berlangsung")
    assert has_element?(view, "#report-item-#{first.id}", "Cek audio")
    refute has_element?(view, "#report-item-#{deleted.id}")

    before_notes = logs(event)
    assert {:error, :locked} = Events.run(event.id, owner, {:set_run_note, first.id, "Dilarang"})

    assert render_submit(form(view, "#evaluation-form", evaluation: %{notes: "Evaluasi final"})) =~
             "Catatan evaluasi tersimpan"

    assert logs(event) == before_notes
  end

  test "owner and editor can save notes, controller cannot forge the action, and conflicts retain drafts",
       %{
         conn: conn,
         user: owner
       } do
    event = event_fixture(owner)
    editor = user_fixture()
    controller = user_fixture()
    member_fixture(event, editor, :editor)
    member_fixture(event, controller, :controller)
    add_item_fixture(owner, event)
    run(event, owner, :start_event)
    run(event, owner, :finish_event)

    {:ok, owner_view, _html} = live(conn, ~p"/events/#{event.id}/report")

    {:ok, editor_view, _html} =
      live(log_in_user(build_conn(), editor), ~p"/events/#{event.id}/report")

    {:ok, controller_view, _html} =
      live(log_in_user(build_conn(), controller), ~p"/events/#{event.id}/report")

    {:ok, %{event: %{rev: rev}}} = Reports.fetch(event.id, owner)

    assert render_change(
             form(editor_view, "#evaluation-form", evaluation: %{notes: "Draf editor"})
           ) =~ "Draf editor"

    assert render_submit(
             form(owner_view, "#evaluation-form", evaluation: %{notes: "<script>owner</script>"})
           ) =~
             "&lt;script&gt;owner&lt;/script&gt;"

    assert render_submit(editor_view, "save_notes", %{
             "evaluation" => %{"notes" => "Draf editor", "rev" => "#{rev}"}
           }) =~
             "Tinjau catatan tersimpan"

    assert has_element?(editor_view, "textarea", "Draf editor")

    assert render_submit(
             form(editor_view, "#evaluation-form", evaluation: %{notes: "Catatan editor"})
           ) =~
             "Catatan evaluasi tersimpan"

    refute has_element?(controller_view, "#evaluation-form")
    assert has_element?(controller_view, ".report-evaluation .report-note", "Catatan editor")

    assert render_submit(controller_view, "save_notes", %{
             "evaluation" => %{"notes" => "Palsu", "rev" => "#{rev + 2}"}
           }) =~
             "Catatan evaluasi tidak dapat diubah"

    assert {:ok, %{event: %{evaluation_notes: "Catatan editor"}}} = Reports.fetch(event.id, owner)
  end

  test "unauthenticated crew and users from other events cannot open the report", %{user: owner} do
    event = event_fixture(owner)
    other = user_fixture()
    event_fixture(other)
    path = ~p"/events/#{event.id}/report"

    assert {:error, {:redirect, %{to: "/events"}}} =
             live(log_in_user(build_conn(), other), path)

    assert {:ok, token} = Events.run(event.id, owner, {:create_crew_link, %{view_role: :semua}})
    crew = get(build_conn(), ~p"/c/#{token}")
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(recycle(crew), path)
  end

  defp inspect_final_report(event, owner, [first, skipped, added], deleted) do
    history = logs(event)
    assert undo = Enum.find(history, &(&1.kind == :undo))
    assert Enum.any?(history, &(&1.item_id == deleted.id and &1.kind == :item_started))

    effective = Enum.reject(history, &(&1.group_id == undo.payload["undone_group_id"]))
    assert {:ok, %{items: rows, summary: summary}} = Reports.fetch(event.id, owner)

    assert Enum.map(rows, &{&1.id, &1.status}) == [
             {first.id, :done},
             {skipped.id, :skipped},
             {added.id, :done}
           ]

    for %{status: :done} = row <- rows do
      started = find_log(effective, :item_started, row.id)
      finished = find_log(effective, :item_finished, row.id)
      assert row.actual_started_at == started.at
      assert row.actual_ended_at == finished.at
      assert row.actual_duration_seconds == DateTime.diff(finished.at, started.at)
      assert row.run_note == finished.payload["after"]["note"]
    end

    assert find_log(effective, :item_skipped, skipped.id)
    started = find_log(effective, :event_started, nil)
    finished = find_log(effective, :event_finished, nil)
    assert summary.actual_seconds == DateTime.diff(finished.at, started.at)
    assert summary.planned_seconds == 260
    assert summary.delta_seconds == 20
    assert summary.total_start_delay_seconds == 140
    assert [%{baseline_duration_seconds: 60}, _, %{baseline_duration_seconds: 30}] = rows
  end

  defp logs(event) do
    Repo.all(
      from log in RunLog, where: log.event_id == ^event.id, order_by: [log.rev_after, log.id]
    )
  end

  defp find_log(history, kind, id),
    do: Enum.find(history, &(&1.kind == kind and &1.item_id == id))

  defp advance(clock, seconds), do: Agent.update(clock, fn _ -> DateTime.add(@start, seconds) end)

  defp run(event, owner, command) do
    {:ok, %{event: %{rev: rev}}} = Reports.fetch(event.id, owner)
    assert {:ok, _} = Events.run(event.id, owner, command, expected_rev: rev)
  end

  defp restore_clock({:ok, prior}), do: Application.put_env(:orchestr, :clock, prior)
  defp restore_clock(:error), do: Application.delete_env(:orchestr, :clock)
end
