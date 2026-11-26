# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Clock do
  @moduledoc "Provides the current UTC time for the application."

  @doc "Returns the current UTC time using the configured clock."
  @spec now() :: DateTime.t()
  def now do
    clock = Application.get_env(:orchestr, :clock, &DateTime.utc_now/0)
    clock.()
  end
end
