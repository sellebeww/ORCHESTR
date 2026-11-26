# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Reports.CSVTest do
  use ExUnit.Case, async: true

  alias Orchestr.Events.Event
  alias Orchestr.Reports.CSV

  test "encodes BOM, record endings, Jakarta time, durations, escaped quotes and multiline notes" do
    item =
      row(
        title: ~s(Sesi "Bersama", bagian 1),
        run_note: "Satu\nDua\r\nTiga",
        added_while_live: true
      )

    assert <<0xEF, 0xBB, 0xBF, body::binary>> = encode([item])
    assert body =~ "Mata acara,Mulai baseline (Asia/Jakarta)"
    assert body =~ "\r\n\"Sesi \"\"Bersama\"\", bagian 1\",2026-11-27 00:00:00,65,01:05,"

    assert body =~
             "2026-11-26 23:59:20,2026-11-27 00:00:25,65,01:05,-40,0,Selesai,\"Satu\nDua\r\nTiga\",Ya\r\n"
  end

  test "neutralizes all unsafe user text prefixes while preserving calculated negative numbers" do
    for prefix <- ["=", "+", "-", "@", "\t", "\r", "\n", "  ="] do
      body = encode([row(title: prefix <> "formula", run_note: prefix <> "note")])
      assert body =~ "'" <> prefix <> "formula"
      assert body =~ "'" <> prefix <> "note"
      assert body =~ ",-40,0,Selesai,"
      refute body =~ ",'-40,"
    end
  end

  test "attachment names use Jakarta date and encode a safe ASCII slug" do
    params = %{event: %Event{name: ~s(Féstival "Kru")}, generated_at: ~U[2026-11-26 17:02:00Z]}
    assert CSV.filename(params) == "orchestr-laporan-festival-kru-20261127.csv"

    assert CSV.filename(%{params | event: %Event{name: "🎉"}}) ==
             "orchestr-laporan-acara-20261127.csv"
  end

  defp encode(items), do: %{items: items} |> CSV.encode() |> IO.iodata_to_binary()

  defp row(attrs) do
    Map.merge(
      %{
        title: "Agenda",
        baseline_start_at: ~U[2026-11-26 17:00:00Z],
        baseline_duration_seconds: 65,
        actual_started_at: ~U[2026-11-26 16:59:20Z],
        actual_ended_at: ~U[2026-11-26 17:00:25Z],
        actual_duration_seconds: 65,
        start_delta_seconds: -40,
        duration_delta_seconds: 0,
        status: :done,
        run_note: nil,
        added_while_live: false
      },
      Map.new(attrs)
    )
  end
end
