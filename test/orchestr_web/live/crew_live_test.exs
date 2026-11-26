# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.CrewLiveTest do
  use OrchestrWeb.ConnCase, async: false

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures
  import Phoenix.LiveViewTest

  alias Orchestr.Crew.Link
  alias Orchestr.Events
  alias Orchestr.Repo
  alias OrchestrWeb.Presence

  setup do
    owner = user_fixture()
    %{owner: owner, event: event_fixture(owner)}
  end

  test "filters initial HTML, subsequent LiveView updates, and all process assigns", %{
    owner: owner,
    event: event
  } do
    stage =
      add_item_fixture(owner, event, %{
        title: "Panggung berjalan",
        audiences: [:panggung],
        notes: "PRIVATE_GENERAL_STAGE",
        person_in_charge: "PRIVATE_STAGE_PERSON",
        role_notes: %{"panggung" => "PRIVATE_STAGE"}
      })

    shared =
      add_item_fixture(owner, event, %{
        title: "Sesi bersama",
        notes: "SHARED_GENERAL",
        role_notes: %{"panggung" => "PRIVATE_STAGE_SHARED", "konsumsi" => "FOR_CATERING"}
      })

    {catering, catering_html} = open_crew(owner, event, :konsumsi, "Katering")
    {all, all_html} = open_crew(owner, event, :semua, "Semua")
    assert catering_html =~ "FOR_CATERING"
    assert catering_html =~ "SHARED_GENERAL"
    assert all_html =~ "PRIVATE_GENERAL_STAGE"
    assert all_html =~ "PRIVATE_STAGE_SHARED"
    refute catering_html =~ stage.title
    refute catering_html =~ "PRIVATE_STAGE"

    assert {:ok, _} = Events.run(event.id, owner, :start_event)
    assert {:ok, view} = Events.view(event.id, owner)
    assert {:ok, _} = Events.run(event.id, owner, {:start_item, stage.id}, expected_rev: view.rev)
    assert has_element?(catering, "#crew-countdown-#{stage.id}")
    assert render(catering) =~ stage.title
    refute has_element?(catering, "#crew-item-#{stage.id}")
    refute render(catering) =~ "PRIVATE_STAGE"
    refute render(catering) =~ "PRIVATE_GENERAL_STAGE"

    assert {:ok, _} =
             Events.run(
               event.id,
               owner,
               {:update_item, shared.id,
                %{role_notes: %{"panggung" => "NEW_PRIVATE", "konsumsi" => "NEW_CATERING"}}}
             )

    assert has_element?(catering, "#crew-item-#{shared.id}", "NEW_CATERING")
    refute render(catering) =~ "NEW_PRIVATE"
    assert has_element?(all, "#crew-item-#{shared.id}", "NEW_PRIVATE")

    assigns = :sys.get_state(catering.pid).socket.assigns
    data = inspect(assigns, limit: :infinity, printable_limit: :infinity)

    for secret <- ~w(PRIVATE_STAGE PRIVATE_GENERAL_STAGE PRIVATE_STAGE_PERSON NEW_PRIVATE) do
      refute data =~ secret
    end

    assert Map.keys(assigns.view.running) |> Enum.sort() == [:id, :target_at, :title]
    assert {:ok, member_view} = Events.view(event.id, owner)
    expected = Enum.find(member_view.schedule, &(&1.item_id == shared.id))
    assert [crew_row] = assigns.view.items
    assert crew_row.projected_start == expected.projected_start
    assert crew_row.delay_seconds == expected.delay_seconds

    assert render_click(catering, "command", %{"action" => "finish_event"}) =~
             "hanya untuk dibaca"

    assert {:ok, %{event: %{status: :live}}} = Events.view(event.id, owner)
  end

  test "revocation disconnects all matching browsers and leaves independent links active", %{
    owner: owner,
    event: event
  } do
    assert {:ok, token} =
             Events.run(event.id, owner, {:create_crew_link, %{view_role: :panggung}})

    assert {:ok, grant} = Events.crew_grant(token)
    conn_a = enter_name(token, "Sama")
    conn_b = enter_name(token, "Sama")
    {:ok, first, _} = live(recycle(conn_a), redirected_to(conn_a))
    {:ok, second, _} = live(recycle(conn_b), redirected_to(conn_b))
    {another, _} = open_crew(owner, event, :talent, "Talent")
    group = Presence.list(Presence.topic(event.id))

    assert Enum.count(group, fn {_key, entry} -> Enum.any?(entry.metas, &(&1.name == "Sama")) end) ==
             2

    assert {:ok, _} = Events.run(event.id, owner, {:revoke_crew_link, grant.link_id})
    assert_redirect(first, "/tautan-tidak-tersedia")
    assert_redirect(second, "/tautan-tidak-tersedia")
    assert has_element?(another, ".crew-page")

    assert {:error, {:redirect, %{to: "/tautan-tidak-tersedia"}}} =
             live(recycle(conn_a), redirected_to(conn_a))
  end

  test "reconnect and corrective reads recover a missed crew revision", %{
    owner: owner,
    event: event
  } do
    item = add_item_fixture(owner, event)

    assert {:ok, token} =
             Events.run(event.id, owner, {:create_crew_link, %{view_role: :konsumsi}})

    conn = enter_name(token, "Konsumsi")
    path = redirected_to(conn)
    {:ok, view, _html} = live(recycle(conn), path)
    assert has_element?(view, "#connection-status[role=status][phx-hook=LastSync][data-rev='2']")
    assert has_element?(view, "a[href='#{path}/print']", "Cetak")
    assert has_element?(view, "a[download][href='#{path}/snapshot.html']")

    :sys.replace_state(view.pid, fn state ->
      Phoenix.PubSub.unsubscribe(Orchestr.PubSub, Events.topic(event.id))
      state
    end)

    assert {:ok, 3} = Events.run(event.id, owner, {:update_item, item.id, %{title: "Menu baru"}})
    assert has_element?(view, "#connection-status[data-rev='2']")
    refute has_element?(view, "h3", "Menu baru")

    {:ok, reconnected, _html} = live(recycle(conn), path)
    assert has_element?(reconnected, "#connection-status[data-rev='3']")
    assert has_element?(reconnected, "h3", "Menu baru")

    send(view.pid, :event_resync)
    :sys.get_state(view.pid)
    assert has_element?(view, "#connection-status[data-rev='3']")
    assert has_element?(view, "h3", "Menu baru")
  end

  test "connected crew are redirected at expiry even without a rundown mutation", %{
    owner: owner,
    event: event
  } do
    assert {:ok, token} =
             Events.run(event.id, owner, {:create_crew_link, %{view_role: :panggung}})

    assert {:ok, grant} = Events.crew_grant(token)
    deadline = DateTime.add(Orchestr.Clock.now(), 2, :second)

    Repo.get!(Link, grant.link_id)
    |> Ecto.Changeset.change(expires_at: deadline)
    |> Repo.update!()

    # Refresh the snapshot after adjusting fixture data, then leave it unchanged while connected.
    assert {:ok, _} = Events.run(event.id, owner, {:update_event, %{name: event.name}})
    conn = enter_name(token, "Panggung")
    {:ok, view, _} = live(recycle(conn), redirected_to(conn))
    assert_redirect(view, "/tautan-tidak-tersedia", 3500)
  end

  test "trims and escapes display names, deduplicates tabs and rejects names over 40 characters",
       %{owner: owner, event: event} do
    assert {:ok, token} =
             Events.run(event.id, owner, {:create_crew_link, %{view_role: :panggung}})

    entry = get(build_conn(), ~p"/c/#{token}")
    {:ok, grant} = Events.crew_grant(token)

    incorrect =
      post(recycle(entry), ~p"/c/name/#{grant.link_id}", name: String.duplicate("x", 41))

    assert html_response(incorrect, 422) =~ "1–40 karakter"

    valid = enter_name(token, "  <script>crew</script>  ")
    assert get_session(valid, :crew_name) == "<script>crew</script>"
    {:ok, crew_one, _} = live(recycle(valid), redirected_to(valid))
    {:ok, crew_two, _} = live(recycle(valid), redirected_to(valid))
    owner_conn = log_in_user(build_conn(), owner)
    {:ok, editor, _} = live(owner_conn, ~p"/events/#{event.id}")
    {:ok, panel, _} = live(owner_conn, ~p"/events/#{event.id}/run")
    assert render(editor) =~ "&lt;script&gt;crew&lt;/script&gt;"
    assert render(panel) =~ "&lt;script&gt;crew&lt;/script&gt;"
    assert has_element?(crew_two, "#event-online h2", "2 orang")
    assert has_element?(editor, "#event-online h2", "2 orang")
    assert has_element?(panel, "#event-online h2", "2 orang")

    topic = Presence.topic(event.id)
    Phoenix.PubSub.subscribe(Orchestr.PubSub, topic)
    tracks = Presence.list(topic)
    assert Enum.sort(Enum.map(tracks, fn {_key, data} -> length(data.metas) end)) == [2, 2]

    for {_key, data} <- tracks, meta <- data.metas do
      assert Enum.sort(Map.keys(Map.drop(meta, [:phx_ref, :phx_ref_prev]))) == [
               :joined_at,
               :name,
               :role
             ]
    end

    GenServer.stop(crew_one.pid, :normal)
    assert_receive %Phoenix.Socket.Broadcast{event: "presence_diff", payload: %{leaves: leaves}}
    assert map_size(leaves) == 1
    assert has_element?(panel, "#event-online h2", "2 orang")

    GenServer.stop(crew_two.pid, :normal)
    assert_receive %Phoenix.Socket.Broadcast{event: "presence_diff", payload: %{leaves: leaves}}
    assert map_size(leaves) == 1
    assert has_element?(editor, "#event-online h2", "1 orang")
  end

  defp open_crew(owner, event, role, name) do
    assert {:ok, token} = Events.run(event.id, owner, {:create_crew_link, %{view_role: role}})
    conn = enter_name(token, name)
    {:ok, view, html} = live(recycle(conn), redirected_to(conn))
    {view, html}
  end

  defp enter_name(token, name) do
    entry = get(build_conn(), ~p"/c/#{token}")
    assert {:ok, grant} = Events.crew_grant(token)
    assert redirected_to(entry) == ~p"/c/view/#{grant.link_id}"
    post(recycle(entry), ~p"/c/name/#{grant.link_id}", name: name)
  end
end
