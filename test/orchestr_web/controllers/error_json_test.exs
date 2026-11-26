# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.ErrorJSONTest do
  use OrchestrWeb.ConnCase, async: true

  test "renders 404" do
    assert OrchestrWeb.ErrorJSON.render("404.json", %{}) == %{errors: %{detail: "Not Found"}}
  end

  test "renders 500" do
    assert OrchestrWeb.ErrorJSON.render("500.json", %{}) ==
             %{errors: %{detail: "Internal Server Error"}}
  end
end
