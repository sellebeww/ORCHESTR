# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.ReportCSVController do
  use OrchestrWeb, :controller

  alias Orchestr.Reports
  alias Orchestr.Reports.CSV

  def show(conn, %{"id" => id}) do
    conn = put_resp_header(conn, "cache-control", "no-store")

    case Reports.fetch(id, conn.assigns.current_scope.user) do
      {:ok, report} ->
        filename = CSV.filename(report)

        conn
        |> put_resp_content_type("text/csv")
        |> put_resp_header("content-disposition", ~s(attachment; filename="#{filename}"))
        |> send_resp(200, CSV.encode(report))

      {:error, _reason} ->
        conn |> put_status(:not_found) |> text("Acara tidak ditemukan atau tidak dapat dibuka.")
    end
  end
end
