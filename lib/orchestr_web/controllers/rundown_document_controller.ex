# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.RundownDocumentController do
  use OrchestrWeb, :controller

  alias Orchestr.Events
  alias OrchestrWeb.{CrewSession, RundownDocumentHTML}
  alias OrchestrWeb.Plugs.LinkPath

  def member_print(conn, params), do: member_document(conn, params, :print)
  def member_snapshot(conn, params), do: member_document(conn, params, :snapshot)
  def crew_print(conn, params), do: crew_document(conn, params, :print)
  def crew_snapshot(conn, params), do: crew_document(conn, params, :snapshot)
  def token_print(conn, _params), do: token_document(conn, :print)
  def token_snapshot(conn, _params), do: token_document(conn, :snapshot)

  defp member_document(conn, %{"id" => id}, kind) do
    case Events.view(id, conn.assigns.current_scope.user) do
      {:ok, view} ->
        document(conn, view, kind)

      {:error, _reason} ->
        conn
        |> put_resp_header("cache-control", "no-store")
        |> put_status(:not_found)
        |> text("Acara tidak ditemukan atau tidak dapat dibuka.")
    end
  end

  defp crew_document(conn, %{"id" => id}, kind) do
    crew_document(conn, CrewSession.grant(get_session(conn), id), kind)
  end

  defp crew_document(conn, grant_result, kind) do
    with {:ok, grant} <- grant_result,
         {:ok, view} <- Events.view(grant.event_id, grant) do
      document(conn, view, kind)
    else
      {:error, _reason} -> redirect(conn, to: ~p"/tautan-tidak-tersedia")
    end
  end

  defp token_document(conn, kind) do
    crew_document(conn, Events.crew_grant(LinkPath.take_token()), kind)
  end

  defp document(conn, view, kind) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("content-security-policy", RundownDocumentHTML.content_security_policy())
    |> put_root_layout(false)
    |> put_layout(false)
    |> put_attachment(view, kind)
    |> render(:document, view: view, rows: RundownDocumentHTML.rows(view), kind: kind)
  end

  defp put_attachment(conn, _view, :print), do: conn

  defp put_attachment(conn, view, :snapshot) do
    filename = RundownDocumentHTML.snapshot_filename(view)
    put_resp_header(conn, "content-disposition", ~s(attachment; filename="#{filename}"))
  end
end
