# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.Plugs.RateLimit do
  @moduledoc "Enforces a configured request limit for a router pipeline."

  import Plug.Conn
  alias Orchestr.RateLimiter

  @behaviour Plug

  @impl true
  def init(opts), do: Keyword.fetch!(opts, :bucket)

  @impl true
  def call(conn, bucket) do
    case RateLimiter.check(bucket, conn.remote_ip) do
      {:allow, _count} ->
        conn

      {:deny, retry_after_ms} ->
        conn
        |> put_resp_content_type("text/plain")
        |> put_resp_header(
          "retry-after",
          Integer.to_string(max(1, div(retry_after_ms + 999, 1000)))
        )
        |> send_resp(:too_many_requests, "Terlalu banyak percobaan. Coba lagi nanti.")
        |> halt()
    end
  end
end
