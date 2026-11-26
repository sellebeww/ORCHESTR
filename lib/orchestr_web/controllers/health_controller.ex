# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.HealthController do
  use OrchestrWeb, :controller

  alias Orchestr.Repo

  def show(conn, _params) do
    conn = Plug.Conn.put_resp_header(conn, "cache-control", "no-store")

    case Repo.query("SELECT 1", [], timeout: 1_000, log: false) do
      {:ok, _result} ->
        json(conn, %{status: "ok"})

      {:error, _reason} ->
        conn |> put_status(:service_unavailable) |> json(%{status: "unavailable"})
    end
  end
end
