# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.SecurityHeadersTest do
  use OrchestrWeb.ConnCase, async: true

  import ExUnit.CaptureLog

  alias Phoenix.Socket.Transport

  test "protects browser responses and keeps the page compatible with strict CSP", %{conn: conn} do
    conn = get(conn, ~p"/")
    html = conn |> html_response(200) |> Floki.parse_document!()

    assert [csp] = get_resp_header(conn, "content-security-policy")
    assert csp =~ "script-src 'self'"
    assert csp =~ "connect-src 'self'"
    assert csp =~ "frame-ancestors 'none'"
    refute csp =~ "'unsafe-inline'"
    assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]
    assert get_resp_header(conn, "x-frame-options") == ["DENY"]
    assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
    assert Floki.attribute(html, "html", "lang") == ["id"]
    assert Floki.attribute(html, ~s(meta[name="author"]), "content") == ["Vassel Goleyu"]
    assert Floki.attribute(html, ~s(meta[name="csrf-token"]), "content") != []
    assert Floki.find(html, "script:not([src])") == []
    assert Floki.text(Floki.find(html, "footer")) =~ "© 2026 Vassel Goleyu"
  end

  test "drops sensitive authentication values from the Phoenix logger" do
    params = %{"token" => "hidden", "password" => "hidden", "invite" => "hidden"}

    assert Phoenix.Logger.filter_values(params) ==
             Map.new(params, fn {key, _value} -> {key, "[FILTERED]"} end)

    assert OrchestrWeb.Endpoint.request_log_level(%{path_info: ["users", "log-in", "hidden"]}) ==
             false
  end

  test "rejects oversized form requests before handling authentication", %{conn: conn} do
    request = put_req_header(conn, "content-type", "application/x-www-form-urlencoded")
    body = "payload=" <> String.duplicate("a", 262_144)

    assert_error_sent 413, fn -> post(request, ~p"/users/log-in", body) end
  end

  test "production transport configuration accepts only the configured public origin", %{
    conn: conn
  } do
    code = """
    config = Config.Reader.read!("config/runtime.exs", env: :prod, target: :host)
    origins = config |> Keyword.fetch!(:orchestr) |> Keyword.fetch!(OrchestrWeb.Endpoint) |> Keyword.fetch!(:check_origin)
    IO.write(Enum.join(origins, ","))
    """

    assert {origin, 0} =
             System.cmd(System.find_executable("elixir"), ["-e", code],
               env: [
                 {"DATABASE_URL", "ecto://postgres@localhost/test"},
                 {"SECRET_KEY_BASE", String.duplicate("s", 64)},
                 {"PHX_HOST", "orchestr.example.invalid"},
                 {"PHX_SCHEME", "https"},
                 {"PHX_PUBLIC_PORT", "8443"}
               ]
             )

    assert origin == "https://orchestr.example.invalid:8443"
    opts = [check_origin: [origin]]
    request = put_req_header(conn, "origin", origin)

    refute Transport.check_origin(request, OrchestrWeb.Endpoint, OrchestrWeb.Endpoint, opts).halted

    capture_log(fn ->
      request = put_req_header(conn, "origin", "https://other.example.invalid")
      response = Transport.check_origin(request, OrchestrWeb.Endpoint, OrchestrWeb.Endpoint, opts)
      assert response.halted
      assert response.status == 403
    end)
  end
end
