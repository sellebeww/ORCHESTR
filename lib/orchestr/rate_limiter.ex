# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.RateLimiter do
  @moduledoc "Tracks short-lived, per-route request limits."

  use Hammer, backend: :ets, algorithm: :fix_window_per_key

  @doc "Consumes one request from a configured bucket for the given peer."
  @spec check(atom(), :inet.ip_address()) :: {:allow, pos_integer()} | {:deny, non_neg_integer()}
  def check(bucket, address) do
    {window_ms, limit} = :orchestr |> Application.fetch_env!(:rate_limits) |> Map.fetch!(bucket)
    hit({bucket, address}, window_ms, limit)
  end
end
