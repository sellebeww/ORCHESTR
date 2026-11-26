# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.AccessLinkController do
  use OrchestrWeb, :controller

  alias Orchestr.Events
  alias OrchestrWeb.CrewSession
  alias OrchestrWeb.Plugs.LinkPath

  def invite(conn, _params) do
    case Events.invite_reference(LinkPath.take_token()) do
      {:ok, reference} ->
        conn |> put_session(:invite_reference, reference) |> redirect(to: ~p"/join")

      {:error, _reason} ->
        conn |> delete_session(:invite_reference) |> unavailable()
    end
  end

  def preview(conn, _params) do
    case Events.preview_invite(
           get_session(conn, :invite_reference),
           conn.assigns.current_scope.user
         ) do
      {:ok, invitation} -> render(conn, :preview, invitation: invitation)
      {:error, _reason} -> unavailable(conn)
    end
  end

  def accept(conn, _params) do
    result =
      Events.accept_invite(get_session(conn, :invite_reference), conn.assigns.current_scope.user)

    conn = delete_session(conn, :invite_reference)

    case result do
      {:ok, event_id} ->
        conn
        |> put_flash(:info, "Anda bergabung ke acara.")
        |> redirect(to: ~p"/events/#{event_id}")

      {:error, _reason} ->
        unavailable(conn)
    end
  end

  def crew(conn, _params) do
    case Events.crew_grant(LinkPath.take_token()) do
      {:ok, grant} ->
        conn |> CrewSession.store_grant(grant) |> redirect(to: ~p"/c/view/#{grant.link_id}")

      {:error, _reason} ->
        unavailable(conn)
    end
  end

  def crew_name(conn, %{"id" => id}) do
    case valid_grant(conn, id) do
      {:ok, _grant} -> render(conn, :crew_name, id: id, error: nil)
      {:error, _reason} -> unavailable(conn)
    end
  end

  def save_crew_name(conn, %{"id" => id} = params) do
    with {:ok, _grant} <- valid_grant(conn, id),
         {:ok, name} <- CrewSession.display_name(params["name"]) do
      conn |> put_session(:crew_name, name) |> redirect(to: ~p"/c/view/#{id}")
    else
      :error ->
        conn
        |> put_status(:unprocessable_entity)
        |> render(:crew_name, id: id, error: "Isi nama tampilan dengan 1–40 karakter.")

      {:error, _reason} ->
        unavailable(conn)
    end
  end

  def neutral(conn, _params) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_status(:not_found)
    |> render(:neutral)
  end

  defp valid_grant(conn, id) do
    with {:ok, grant} <- CrewSession.grant(get_session(conn), id),
         {:ok, _view} <- Events.view(grant.event_id, grant) do
      {:ok, grant}
    end
  end

  defp unavailable(conn), do: redirect(conn, to: ~p"/tautan-tidak-tersedia")
end
