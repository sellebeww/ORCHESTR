# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.ErrorHTMLTest do
  use OrchestrWeb.ConnCase, async: true

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template, only: [render_to_string: 4]

  test "renders 404.html" do
    assert render_to_string(OrchestrWeb.ErrorHTML, "404", "html", []) =~ "Halaman tidak ditemukan"
  end

  test "renders 500.html" do
    assert render_to_string(OrchestrWeb.ErrorHTML, "500", "html", []) =~ "Terjadi kesalahan"
  end
end
