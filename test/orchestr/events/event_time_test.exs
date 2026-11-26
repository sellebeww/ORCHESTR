# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.EventTimeTest do
  use Orchestr.DataCase, async: true

  import Orchestr.AccountsFixtures

  alias Orchestr.Events
  alias Orchestr.Events.Event

  test "stores UTC with microseconds and defaults to Jakarta" do
    owner = user_fixture()

    assert {:ok, event} =
             Events.create_event(owner, %{
               name: "Rundown",
               local_start: "2026-11-26T09:00:11.123456"
             })

    event = Events.get_event_for!(owner, event.id)
    assert event.timezone == "Asia/Jakarta"
    assert event.starts_at == ~U[2026-11-26 02:00:11.123456Z]
    assert DateTime.shift_zone!(event.starts_at, event.timezone).hour == 9
  end

  test "rejects ambiguous and nonexistent local times at DST transitions" do
    inputs = [
      {"2026-03-08T02:30", "tidak tersedia saat perubahan zona waktu"},
      {"2026-11-01T01:30", "ambigu saat perubahan zona waktu"}
    ]

    for {local, message} <- inputs do
      attrs = %{name: "DST", local_start: local, timezone: "America/New_York"}
      assert %{local_start: [^message]} = errors_on(Event.changeset(%Event{}, attrs))
    end
  end
end
