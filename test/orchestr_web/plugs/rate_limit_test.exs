# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.Plugs.RateLimitTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias OrchestrWeb.Plugs.RateLimit

  test "allows requests up to the limit, then halts with 429 and a retry interval" do
    bucket = RateLimit.init(bucket: :test)
    request = %{conn(:post, "/users/log-in") | remote_ip: {192, 0, 2, 10}}

    refute RateLimit.call(request, bucket).halted
    refute RateLimit.call(request, bucket).halted

    denied = RateLimit.call(request, bucket)
    assert denied.halted
    assert denied.status == 429
    assert [retry_after] = get_resp_header(denied, "retry-after")
    assert String.to_integer(retry_after) in 1..60

    refute RateLimit.call(%{request | remote_ip: {192, 0, 2, 11}}, bucket).halted
  end
end
