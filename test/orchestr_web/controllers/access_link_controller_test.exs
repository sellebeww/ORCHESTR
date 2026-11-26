# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.AccessLinkControllerTest do
  use OrchestrWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Orchestr.AccountsFixtures
  import Orchestr.EventsFixtures
  import Phoenix.LiveViewTest

  alias Orchestr.Events

  test "a signed invite reference survives login and can only be accepted by POST", %{conn: conn} do
    owner = user_fixture()
    invited = user_fixture() |> set_password()
    event = event_fixture(owner)
    assert {:ok, token} = Events.run(event.id, owner, {:create_invite, %{role: :editor}})

    entry = get(conn, ~p"/join/#{token}")
    assert redirected_to(entry) == "/join"
    assert get_resp_header(entry, "cache-control") == ["no-store"]
    assert get_resp_header(entry, "referrer-policy") == ["no-referrer"]
    refute inspect(get_session(entry)) =~ token

    login = get(recycle(entry), ~p"/join")
    assert redirected_to(login) == "/users/log-in"

    logged_in =
      post(recycle(login), ~p"/users/log-in",
        user: %{email: invited.email, password: valid_user_password()}
      )

    assert redirected_to(logged_in) == "/join"
    preview = get(recycle(logged_in), ~p"/join")
    assert html_response(preview, 200) =~ "Terima undangan"
    assert [] == Events.list_events_for(invited)

    accepted = post(recycle(preview), ~p"/join")
    assert redirected_to(accepted) == ~p"/events/#{event.id}"
    assert [%{id: id}] = Events.list_events_for(invited)
    assert id == event.id
  end

  test "account registration and email confirmation preserve the pending invitation", %{
    conn: conn
  } do
    owner = user_fixture()
    event = event_fixture(owner)
    assert {:ok, token} = Events.run(event.id, owner, {:create_invite, %{role: :controller}})
    entry = get(conn, ~p"/join/#{token}")
    login_redirect = get(recycle(entry), ~p"/join")
    conn = recycle(login_redirect)
    Application.put_env(:swoosh, :shared_test_process, self())
    on_exit(fn -> Application.delete_env(:swoosh, :shared_test_process) end)

    {:ok, registration, _html} = live(conn, ~p"/users/register")
    attrs = valid_user_attributes()
    address = attrs.email

    assert {:error, {:live_redirect, %{to: "/users/log-in"}}} =
             render_submit(form(registration, "#registration_form", user: attrs))

    assert_receive {:email, %{to: [{_, ^address}]} = email}
    link = email.text_body |> String.split("\n", trim: true) |> Enum.at(1)
    confirmation_path = URI.parse(link).path
    {:ok, confirmation, _html} = live(conn, confirmation_path)
    confirmation_form = form(confirmation, "#confirmation_form")
    render_submit(confirmation_form)
    logged_in = follow_trigger_action(confirmation_form, conn)
    assert redirected_to(logged_in) == "/join"
    assert html_response(get(recycle(logged_in), ~p"/join"), 200) =~ "Pemegang kendali"
  end

  test "credentials are redacted from HTTP telemetry and application logs", %{conn: conn} do
    owner = user_fixture()
    event = event_fixture(owner)
    assert {:ok, invite} = Events.run(event.id, owner, {:create_invite, %{role: :controller}})
    assert {:ok, crew} = Events.run(event.id, owner, {:create_crew_link, %{view_role: :talent}})
    level = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: level) end)
    handler = make_ref()
    :telemetry.attach(handler, [:phoenix, :endpoint, :start], &__MODULE__.request_path/4, self())
    on_exit(fn -> :telemetry.detach(handler) end)

    log =
      capture_log(fn ->
        assert redirected_to(get(conn, ~p"/join/#{invite}")) == "/join"
        assert redirected_to(get(build_conn(), ~p"/c/#{crew}")) =~ "/c/view/"
        assert get(build_conn(), ~p"/c/#{crew}/print").status == 200
        assert get(build_conn(), ~p"/c/#{crew}/snapshot.html").status == 200
      end)

    refute log =~ invite
    refute log =~ crew
    assert_receive {:request_path, "/join/_credential", ["join", "_credential"]}
    assert_receive {:request_path, "/c/_credential", ["c", "_credential"]}
    assert_receive {:request_path, "/c/_credential/print", ["c", "_credential", "print"]}

    assert_receive {:request_path, "/c/_credential/snapshot.html",
                    ["c", "_credential", "snapshot.html"]}
  end

  test "unknown and revoked entries and direct view URLs share a neutral destination", %{
    conn: conn
  } do
    owner = user_fixture()
    event = event_fixture(owner)

    assert {:ok, token} =
             Events.run(event.id, owner, {:create_crew_link, %{view_role: :panggung}})

    assert {:ok, grant} = Events.crew_grant(token)
    assert {:ok, 2} = Events.run(event.id, owner, {:revoke_crew_link, grant.link_id})

    for path <- [~p"/c/#{token}", ~p"/c/invalid", ~p"/join/invalid", ~p"/c/name/#{grant.link_id}"] do
      assert redirected_to(get(build_conn(), path)) == "/tautan-tidak-tersedia"
    end

    neutral = get(conn, ~p"/tautan-tidak-tersedia")
    assert html_response(neutral, 404) =~ "Tautan tidak tersedia"
  end

  test "applies independent 429 limits to crew and invite paths" do
    limits = Application.fetch_env!(:orchestr, :rate_limits)
    Application.put_env(:orchestr, :rate_limits, %{limits | crew: {60_000, 1}, join: {60_000, 1}})
    on_exit(fn -> Application.put_env(:orchestr, :rate_limits, limits) end)

    conn = %{build_conn() | remote_ip: {192, 0, 2, 40}}
    assert get(conn, ~p"/c/invalid").status == 302
    assert get(conn, ~p"/join/invalid").status == 302
    assert get(conn, ~p"/c/invalid").status == 429
    assert get(conn, ~p"/c/invalid/print").status == 429
    assert get(conn, ~p"/c/invalid/snapshot.html").status == 429
    assert get(conn, ~p"/c/view/#{Ecto.UUID.generate()}/snapshot.html").status == 429
    assert get(conn, ~p"/join/invalid").status == 429
  end

  @doc false
  def request_path(_event, _measurements, %{conn: conn}, receiver) when self() == receiver,
    do: send(receiver, {:request_path, conn.request_path, conn.path_info})

  def request_path(_event, _measurements, _metadata, _receiver), do: :ok
end
