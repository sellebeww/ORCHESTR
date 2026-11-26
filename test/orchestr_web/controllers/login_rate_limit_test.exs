# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.LoginRateLimitTest do
  use OrchestrWeb.ConnCase, async: false

  test "rate limits both password submissions and opening login links" do
    original_limits = Application.fetch_env!(:orchestr, :rate_limits)
    Application.put_env(:orchestr, :rate_limits, Map.put(original_limits, :login, {60_000, 2}))
    on_exit(fn -> Application.put_env(:orchestr, :rate_limits, original_limits) end)

    conn = %{build_conn() | remote_ip: {192, 0, 2, 20}}
    credentials = %{"user" => %{"email" => "unregistered@example.com", "password" => "unused"}}

    for _ <- 1..2 do
      assert conn |> post(~p"/users/log-in", credentials) |> redirected_to() == ~p"/users/log-in"
    end

    denied_post = post(conn, ~p"/users/log-in", credentials)
    denied_link = get(conn, ~p"/users/log-in/expired")
    assert denied_post.status == 429
    assert denied_link.status == 429
    assert get_resp_header(denied_post, "retry-after") != []
  end
end
