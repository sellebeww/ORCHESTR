# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.Plugs.LinkPathTest do
  use ExUnit.Case, async: true

  import Plug.Test

  alias OrchestrWeb.Plugs.LinkPath

  test "malformed bearer paths are private before telemetry for every HTTP method" do
    private = "private-test-marker"

    for method <- [:get, :post], prefix <- ["join", "c"] do
      request = conn(method, "/#{prefix}/#{private}/#{private}?value=#{private}")
      redacted = LinkPath.call(request, LinkPath.init([]))
      assert redacted.request_path == "/#{prefix}/_credential/_unmatched"
      assert redacted.path_info == [prefix, "_credential", "_unmatched"]
      assert redacted.query_string == ""
      assert LinkPath.take_token() == if(method == :get, do: private)
    end
  end
end
