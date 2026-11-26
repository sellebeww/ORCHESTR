# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Duration do
  @moduledoc "Formats whole durations without carrying hours into a separate field."

  @doc "Formats non-negative seconds as mm:ss."
  @spec clock(non_neg_integer()) :: String.t()
  def clock(seconds) do
    minutes = seconds |> div(60) |> Integer.to_string() |> String.pad_leading(2, "0")
    seconds = seconds |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")
    "#{minutes}:#{seconds}"
  end
end
