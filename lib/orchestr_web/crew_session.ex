# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.CrewSession do
  @moduledoc "Stores verified crew references and a display name in the signed session."

  import Plug.Conn

  alias Orchestr.Crew.Grant

  @doc "Adds a verified link reference to the browser's bounded grant list."
  def store_grant(conn, %Grant{} = grant) do
    grants = get_session(conn, :crew_grants) || []
    grants = Enum.reject(grants, fn {id, _} -> id == grant.link_id end)
    grants = Enum.take([{grant.link_id, grant.event_id} | grants], 8)

    conn
    |> put_session(:crew_grants, grants)
    |> put_session(:crew_browser_id, get_session(conn, :crew_browser_id) || Ecto.UUID.generate())
  end

  @doc "Fetches the requested verified reference from the signed session."
  def grant(session, id) do
    with grants when is_list(grants) <- session["crew_grants"],
         {^id, event_id} <- List.keyfind(grants, id, 0) do
      {:ok, %Grant{event_id: event_id, link_id: id}}
    else
      _ -> {:error, :invalid_link}
    end
  end

  @doc "Trims and validates a human-readable crew display name."
  def display_name(name) when is_binary(name) do
    if String.valid?(name) do
      trimmed = String.trim(name)
      if String.length(trimmed) in 1..40, do: {:ok, trimmed}, else: :error
    else
      :error
    end
  end

  def display_name(_name), do: :error
end
