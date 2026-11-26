# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.Plugs.LinkPath do
  @moduledoc "Redacts bearer paths before request telemetry and routing."

  import Plug.Conn

  alias OrchestrWeb.Plugs.RateLimit

  @behaviour Plug
  @token_key {__MODULE__, :request_token}

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    Process.delete(@token_key)
    protect(conn)
  end

  @doc "Consumes the credential for the current HTTP request."
  def take_token, do: Process.delete(@token_key)

  defp protect(%{path_info: [prefix | _]} = conn) when prefix in ["c", "join"] do
    bucket = if prefix == "c", do: :crew, else: :join

    conn
    |> redact()
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("referrer-policy", "no-referrer")
    |> RateLimit.call(bucket)
  end

  defp protect(conn), do: conn

  defp redact(%{method: method, path_info: [prefix, token | suffix]} = conn)
       when suffix == [] or prefix == "join" or token not in ["view", "name"] do
    if method in ["GET", "HEAD"], do: Process.put(@token_key, token)

    path = [prefix, "_credential" | public_suffix(prefix, suffix)]

    %{
      conn
      | path_info: path,
        request_path: "/" <> Enum.join(path, "/"),
        query_string: ""
    }
    |> register_before_send(fn response ->
      Process.delete(@token_key)
      response
    end)
  end

  defp redact(conn), do: conn

  defp public_suffix("c", [name]) when name in ["print", "snapshot.html"], do: [name]
  defp public_suffix(_prefix, []), do: []
  defp public_suffix(_prefix, _suffix), do: ["_unmatched"]
end
