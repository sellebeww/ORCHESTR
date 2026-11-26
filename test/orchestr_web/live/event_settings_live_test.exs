# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.EventSettingsLiveTest do
  use OrchestrWeb.ConnCase, async: true

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures
  import Phoenix.LiveViewTest

  alias Orchestr.Events

  setup :register_and_log_in_user

  test "the confirmed draft deletion returns the owner to the event list", %{
    conn: conn,
    user: owner
  } do
    event = event_fixture(owner)
    add_item_fixture(owner, event)
    {:ok, settings, _html} = live(conn, ~p"/events/#{event.id}/settings")

    assert has_element?(settings, "#delete-event[data-confirm]", "Hapus draf")

    assert {:error, {:live_redirect, %{to: "/events"}}} =
             render_click(element(settings, "#delete-event"))

    assert {:error, :not_found} = Events.view(event.id, owner)
  end

  test "issues every crew role with a copy button and only shows the URL at issuance", %{
    conn: conn,
    user: owner
  } do
    event = event_fixture(owner)
    path = ~p"/events/#{event.id}/settings"
    {:ok, settings, _html} = live(conn, path)

    for role <- [:panggung, :talent, :konsumsi, :dokumentasi, :semua] do
      html = render_submit(form(settings, "#crew-link-form", view_role: role, label: "Kru"))
      assert html =~ "copy-issued-link"
      assert html =~ "/c/"
    end

    {:ok, fresh, _} = live(conn, path)
    refute has_element?(fresh, "#issued-link")
    assert {:ok, data} = Events.settings(event.id, owner)

    assert Enum.sort(Enum.map(data.links, & &1.view_role)) ==
             Enum.sort([:panggung, :talent, :konsumsi, :dokumentasi, :semua])

    refute inspect(data) =~ "token_hash"
    first = hd(data.links)

    assert render_click(element(fresh, "#crew-link-#{first.id} [phx-click=rotate_crew]")) =~
             "Tautan baru"

    assert has_element?(fresh, "#crew-link-#{first.id}", "Tercabut")
  end

  test "issues and revokes member invitations through owner settings", %{conn: conn, user: owner} do
    event = event_fixture(owner)
    {:ok, settings, _html} = live(conn, ~p"/events/#{event.id}/settings")
    html = render_submit(form(settings, "#invite-form", role: :controller))
    assert html =~ "/join/"
    assert has_element?(settings, "#event-invites", "Pemegang kendali")
    assert {:ok, %{invites: [invite]}} = Events.settings(event.id, owner)

    assert render_click(element(settings, "#invite-#{invite.id} [phx-click=revoke_invite]")) =~
             "Tercabut"
  end

  test "an invited editor edits in realtime, role changes apply to open tabs, and removal redirects",
       %{conn: conn, user: owner} do
    event = event_fixture(owner)
    applicant = user_fixture()
    {:ok, token} = Events.run(event.id, owner, {:create_invite, %{role: :editor}})
    {:ok, reference} = Events.invite_reference(token)
    assert {:ok, _} = Events.accept_invite(reference, applicant)
    {:ok, settings, _} = live(conn, ~p"/events/#{event.id}/settings")
    {:ok, owner_view, _} = live(conn, ~p"/events/#{event.id}")

    {:ok, editor_view, _} =
      build_conn() |> log_in_user(applicant) |> live(~p"/events/#{event.id}")

    render_submit(
      form(editor_view, "#add-item-form",
        item: %{title: "Dibuat editor", duration_minutes: 1, duration_seconds: 0}
      )
    )

    assert has_element?(owner_view, "#rundown-items", "Dibuat editor")
    {:ok, %{items: [first]}} = Events.view(event.id, owner)
    render_click(element(editor_view, "#item-#{first.id} [phx-click=edit_item]"))

    render_submit(
      form(editor_view, "#edit-item-form",
        item: %{title: "Diubah editor", duration_minutes: 2, duration_seconds: 0}
      )
    )

    assert has_element?(owner_view, "#item-#{first.id}", "Diubah editor")

    render_submit(
      form(editor_view, "#add-item-form",
        item: %{title: "Kedua", duration_minutes: 1, duration_seconds: 0}
      )
    )

    {:ok, %{items: [_, second]}} = Events.view(event.id, owner)
    render_click(element(editor_view, "#item-#{second.id} [phx-value-direction=up]"))
    assert has_element?(owner_view, "#rundown-items li:first-child h3", "1. Kedua")
    assert {:ok, %{members: [member]}} = Events.settings(event.id, owner)

    render_submit(form(settings, "#member-role-#{member.id}", role: :controller))
    refute has_element?(editor_view, "#add-item-form")
    assert has_element?(owner_view, "#event-online", "Pemegang kendali")

    render_click(element(settings, "#member-#{member.id} [phx-click=remove_member]"))
    assert_redirect(editor_view, "/events")
    refute has_element?(settings, "#member-#{member.id}")
  end
end
