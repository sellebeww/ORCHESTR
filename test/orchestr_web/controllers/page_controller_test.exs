# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.PageControllerTest do
  use OrchestrWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Satu rundown, semua panitia bergerak serentak."
  end
end
