# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.PageController do
  use OrchestrWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
