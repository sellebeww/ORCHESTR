# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Reports.CSV do
  @moduledoc "Encodes report rows for spreadsheet import in Jakarta time."

  alias Orchestr.Duration
  alias Orchestr.Events.Event

  @zone "Asia/Jakarta"
  @header [
    "Mata acara",
    "Mulai baseline (Asia/Jakarta)",
    "Durasi baseline (detik)",
    "Durasi baseline (mm:ss)",
    "Mulai aktual (Asia/Jakarta)",
    "Selesai aktual (Asia/Jakarta)",
    "Durasi aktual (detik)",
    "Durasi aktual (mm:ss)",
    "Selisih mulai (detik)",
    "Selisih durasi (detik)",
    "Status",
    "Catatan keterlambatan",
    "Ditambahkan saat acara berlangsung"
  ]

  @doc "Returns UTF-8 CSV iodata with a BOM and CRLF record endings."
  @spec encode(map()) :: iodata()
  def encode(%{items: rows}), do: [<<0xEF, 0xBB, 0xBF>>, line(@header) | Enum.map(rows, &row/1)]

  @doc "Builds an attachment name using the report generation date in Jakarta."
  @spec filename(map()) :: String.t()
  def filename(%{event: event, generated_at: generated_at}) do
    slug = Event.filename_slug(event.name)
    date = format_time(generated_at, "%Y%m%d")
    "orchestr-laporan-#{slug}-#{date}.csv"
  end

  defp row(item) do
    line([
      protect_text(item.title),
      format_time(item.baseline_start_at),
      item.baseline_duration_seconds,
      duration(item.baseline_duration_seconds),
      format_time(item.actual_started_at),
      format_time(item.actual_ended_at),
      item.actual_duration_seconds,
      duration(item.actual_duration_seconds),
      item.start_delta_seconds,
      item.duration_delta_seconds,
      status(item.status),
      protect_text(item.run_note),
      if(item.added_while_live, do: "Ya", else: "Tidak")
    ])
  end

  defp line(fields), do: [Enum.intersperse(Enum.map(fields, &cell/1), ","), "\r\n"]

  defp cell(nil), do: ""
  defp cell(number) when is_integer(number), do: Integer.to_string(number)

  defp cell(text) do
    if String.contains?(text, [",", "\"", "\n", "\r"]) do
      ["\"", String.replace(text, "\"", "\"\""), "\""]
    else
      text
    end
  end

  defp protect_text(nil), do: nil

  defp protect_text(text) do
    if Regex.match?(~r/\A(?:[\t\r\n]|[[:space:]]*[=+\-@])/u, text), do: "'" <> text, else: text
  end

  defp status(:pending), do: "Menunggu"
  defp status(:running), do: "Berjalan (sementara)"
  defp status(:done), do: "Selesai"
  defp status(:skipped), do: "Dilewati"

  defp duration(nil), do: nil
  defp duration(seconds), do: Duration.clock(seconds)

  defp format_time(time, format \\ "%Y-%m-%d %H:%M:%S")
  defp format_time(nil, _format), do: nil

  defp format_time(time, format),
    do: time |> DateTime.shift_zone!(@zone) |> Calendar.strftime(format)
end
