# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.ReportCSVTest do
  use OrchestrWeb.ConnCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Events

  test "CSV is a downloadable authenticated document for all event members" do
    owner = user_fixture()
    editor = user_fixture()
    controller = user_fixture()
    event = event_fixture(owner, %{name: "Féstival Kampus", timezone: "America/New_York"})
    member_fixture(event, editor, :editor)
    member_fixture(event, controller, :controller)
    add_item_fixture(owner, event, %{title: "=2+2"})
    path = ~p"/events/#{event.id}/report.csv"

    for member <- [owner, editor, controller] do
      conn =
        build_conn() |> log_in_user(member) |> put_req_header("accept", "text/csv") |> get(path)

      assert <<0xEF, 0xBB, 0xBF, csv::binary>> = response(conn, 200)
      assert get_resp_header(conn, "content-type") == ["text/csv; charset=utf-8"]
      assert [header] = get_resp_header(conn, "content-disposition")
      assert header =~ ~r/^attachment; filename="orchestr-laporan-festival-kampus-\d{8}\.csv"$/
      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert csv =~ "\r\n'=2+2,2026-11-26 09:00:00,60,01:00,"
    end
  end

  test "other event members see the same response as a missing event and crew grants do not authorize CSV" do
    owner = user_fixture()
    other = user_fixture()
    event = event_fixture(owner)
    event_fixture(other)
    path = ~p"/events/#{event.id}/report.csv"
    session = log_in_user(build_conn(), other)

    assert response(get(session, path), 404) ==
             response(get(session, ~p"/events/#{Ecto.UUID.generate()}/report.csv"), 404)

    assert {:ok, token} = Events.run(event.id, owner, {:create_crew_link, %{view_role: :semua}})
    crew = get(build_conn(), ~p"/c/#{token}")
    assert redirected_to(get(recycle(crew), path)) == "/users/log-in"
  end
end
