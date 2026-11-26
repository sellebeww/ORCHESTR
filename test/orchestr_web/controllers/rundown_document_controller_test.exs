# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.RundownDocumentControllerTest do
  use OrchestrWeb.ConnCase, async: false

  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures

  alias Orchestr.Events

  @now ~U[2026-11-26 02:04:07.000000Z]

  setup do
    earlier_clock = Application.fetch_env(:orchestr, :clock)
    Application.put_env(:orchestr, :clock, fn -> @now end)
    on_exit(fn -> restore_clock(earlier_clock) end)

    owner = user_fixture()
    event = event_fixture(owner, %{name: ~s(Féstival "Bersama"), venue: "Aula Utama"})
    %{owner: owner, event: event}
  end

  test "member snapshot is self-contained, escaped, and captures projected times and status", %{
    owner: owner,
    event: event
  } do
    title = "<script>alert(1)</script>"
    note = ~s(<img src="https://example.invalid/private"> https://example.invalid/notes)
    first = add_item_fixture(owner, event, %{title: title, notes: note, person_in_charge: "Nara"})
    add_item_fixture(owner, event, %{title: "Mata acara kedua"})
    assert {:ok, 3} = Events.run(event.id, owner, :start_event)
    assert {:ok, 4} = Events.run(event.id, owner, {:start_item, first.id}, expected_rev: 3)

    response = owner |> member_conn() |> get(~p"/events/#{event.id}/snapshot.html")
    html = html_response(response, 200)
    assert get_resp_header(response, "cache-control") == ["no-store"]

    assert get_resp_header(response, "content-disposition") ==
             [~s(attachment; filename="orchestr-festival-bersama-20261126-0904.html")]

    assert html =~ "SNAPSHOT: data statis, dibuat pukul 09:04:07, bukan waktu nyata"
    assert html =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
    assert html =~ "&lt;img src="
    refute html =~ ~r/<(?:script|link|img|iframe)\b|@import|url\(/i
    refute String.replace(html, "https://example.invalid/", "") =~ ~r/https?:\/\//
    refute html =~ "csrf-token"
    assert {:ok, parsed} = Floki.parse_document(html)
    [style] = Floki.find(parsed, "style")
    hash = :crypto.hash(:sha256, Floki.text(style)) |> Base.encode64()
    [policy] = get_resp_header(response, "content-security-policy")
    assert policy =~ "default-src 'none'; style-src 'sha256-#{hash}'"

    assert Floki.attribute(parsed, ~s(meta[http-equiv="Content-Security-Policy"]), "content") ==
             [String.replace_suffix(policy, "; frame-ancestors 'none'", "")]

    assert Floki.find(parsed, "dl dd") |> Enum.map(&Floki.text/1) |> List.last() == "4"
    [running, next] = Floki.find(parsed, "tbody tr")

    assert Floki.find(running, "th, td") |> Enum.map(&Floki.text/1) == [
             title,
             "26-11 09:00:00",
             "26-11 09:04:07",
             "1 mnt 0 dtk",
             "Nara",
             note,
             "Berjalan"
           ]

    assert Floki.find(next, "td") |> Enum.map(&Floki.text/1) |> Enum.take(2) ==
             ["26-11 09:01:00", "26-11 09:05:07"]
  end

  test "print serves the event header and all allowed rows to each member role", %{
    owner: owner,
    event: event
  } do
    controller = user_fixture()
    editor = user_fixture()
    member_fixture(event, controller, :controller)
    member_fixture(event, editor, :editor)
    add_item_fixture(owner, event, %{title: "Khusus panggung", audiences: [:panggung]})

    add_item_fixture(owner, event, %{title: "Acara bersama", role_notes: %{"panggung" => "Kabel"}})

    for member <- [owner, controller, editor] do
      conn = member |> member_conn() |> get(~p"/events/#{event.id}/print")
      html = html_response(conn, 200)
      assert get_resp_header(conn, "content-disposition") == []
      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert html =~ "Féstival &quot;Bersama&quot;"
      assert html =~ "26-11-2026, 09:00:00 (Asia/Jakarta)"
      assert html =~ "Waktu cetak"
      assert html =~ "26-11-2026, 09:04:07 (Asia/Jakarta)"
      assert html =~ "Aula Utama"
      assert html =~ "Khusus panggung"
      assert html =~ "Acara bersama"
      assert html =~ "Kabel"
      assert html =~ "Menunggu"
      assert html =~ "@page { size: A4"
      assert html =~ "tr { break-inside: avoid; }"
    end
  end

  test "token and browser-grant routes reuse the crew projection for both documents", %{
    owner: owner,
    event: event
  } do
    hidden =
      add_item_fixture(owner, event, %{
        title: "Panggung Privat",
        person_in_charge: "PRIVATE_PERSON",
        notes: "PRIVATE_GENERAL",
        audiences: [:panggung]
      })

    add_item_fixture(owner, event, %{
      title: "<script>Menu</script>",
      notes: "<img>",
      role_notes: %{"panggung" => "PRIVATE_ROLE", "konsumsi" => "<script>Hidangan</script>"}
    })

    assert {:ok, catering} =
             Events.run(event.id, owner, {:create_crew_link, %{view_role: :konsumsi}})

    assert {:ok, all} = Events.run(event.id, owner, {:create_crew_link, %{view_role: :semua}})
    assert {:ok, 5} = Events.run(event.id, owner, :start_event)
    assert {:ok, 6} = Events.run(event.id, owner, {:start_item, hidden.id}, expected_rev: 5)

    entry = get(build_conn(), ~p"/c/#{catering}")
    browser_path = redirected_to(entry)

    for suffix <- ["print", "snapshot.html"] do
      direct = get(build_conn(), "/c/#{catering}/#{suffix}")
      assert get_resp_header(direct, "cache-control") == ["no-store"]
      assert get_resp_header(direct, "referrer-policy") == ["no-referrer"]
      html = html_response(direct, 200)
      assert html_response(get(recycle(entry), "#{browser_path}/#{suffix}"), 200) == html
      assert html =~ "Aula Utama"
      assert html =~ "&lt;script&gt;Menu&lt;/script&gt;"
      assert html =~ "&lt;script&gt;Hidangan&lt;/script&gt;"
      assert html =~ "&lt;img&gt;"
      refute html =~ ~r/PRIVATE_|Panggung Privat/
      refute html =~ catering

      all_html = html_response(get(build_conn(), "/c/#{all}/#{suffix}"), 200)
      assert all_html =~ "Panggung Privat"
      assert all_html =~ "PRIVATE_ROLE"
      assert all_html =~ "PRIVATE_GENERAL"
      assert all_html =~ "PRIVATE_PERSON"
    end
  end

  test "member routes require membership for the requested event", %{event: event} do
    other = user_fixture()
    unrelated = event_fixture(other)
    assert unrelated.id != event.id

    for suffix <- ["print", "snapshot.html"] do
      path = "/events/#{event.id}/#{suffix}"
      missing = "/events/#{Ecto.UUID.generate()}/#{suffix}"
      assert redirected_to(get(build_conn(), path)) == "/users/log-in"
      get_document = fn url -> other |> member_conn() |> get(url) |> response(404) end
      assert get_document.(path) == get_document.(missing)
    end
  end

  test "invalid, revoked, expired and missing browser grants share the neutral destination", %{
    owner: owner,
    event: event
  } do
    assert {:ok, revoked} =
             Events.run(event.id, owner, {:create_crew_link, %{view_role: :talent}})

    assert {:ok, expired} =
             Events.run(event.id, owner, {:create_crew_link, %{view_role: :konsumsi}})

    assert {:ok, grant} = Events.crew_grant(revoked)
    revoked_browser = get(build_conn(), ~p"/c/#{revoked}")
    expired_browser = get(build_conn(), ~p"/c/#{expired}")
    assert {:ok, _} = Events.run(event.id, owner, {:revoke_crew_link, grant.link_id})

    references = [
      {build_conn(), "/c/invalid"},
      {build_conn(), "/c/#{revoked}"},
      {recycle(revoked_browser), redirected_to(revoked_browser)},
      {build_conn(), redirected_to(expired_browser)}
    ]

    assert_neutral(references)
    Application.put_env(:orchestr, :clock, fn -> DateTime.add(@now, 30 * 86_400) end)

    assert_neutral([
      {build_conn(), "/c/#{expired}"},
      {recycle(expired_browser), redirected_to(expired_browser)}
    ])
  end

  defp assert_neutral(references) do
    for {browser, path} <- references, suffix <- ["print", "snapshot.html"] do
      response = get(browser, "#{path}/#{suffix}")
      assert redirected_to(response) == "/tautan-tidak-tersedia"
      assert get_resp_header(response, "cache-control") == ["no-store"]
    end
  end

  defp member_conn(user), do: log_in_user(build_conn(), user)
  defp restore_clock({:ok, earlier}), do: Application.put_env(:orchestr, :clock, earlier)
  defp restore_clock(:error), do: Application.delete_env(:orchestr, :clock)
end
