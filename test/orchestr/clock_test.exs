# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.ClockTest do
  use ExUnit.Case, async: false

  alias Orchestr.Clock

  test "supplies UTC microseconds and can use the configured clock" do
    assert %DateTime{time_zone: "Etc/UTC", microsecond: {_, 6}} = Clock.now()

    original = Application.get_env(:orchestr, :clock)

    on_exit(fn ->
      if original do
        Application.put_env(:orchestr, :clock, original)
      else
        Application.delete_env(:orchestr, :clock)
      end
    end)

    fixed = ~U[2026-11-26 08:00:00.123456Z]
    Application.put_env(:orchestr, :clock, fn -> fixed end)

    assert Clock.now() == fixed
    assert {:ok, local_time} = DateTime.shift_zone(fixed, "Asia/Jakarta")
    assert local_time.hour == 15
  end
end
