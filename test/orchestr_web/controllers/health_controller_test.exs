# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.HealthControllerTest do
  use OrchestrWeb.ConnCase, async: true

  test "reports a healthy database without exposing details", %{conn: conn} do
    conn = get(conn, ~p"/healthz")

    assert json_response(conn, 200) == %{"status" => "ok"}
    assert get_resp_header(conn, "cache-control") == ["no-store"]
    assert get_resp_header(conn, "set-cookie") == []
  end
end
