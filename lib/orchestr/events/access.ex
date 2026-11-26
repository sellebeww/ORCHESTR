# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.Access do
  @moduledoc "Maintains memberships and bearer links inside the event transaction."

  import Ecto.Query

  alias Orchestr.Accounts.User
  alias Orchestr.Crew.{Grant, Link}
  alias Orchestr.Events.{Actor, Event, EventInvite, EventMember}
  alias Orchestr.{Repo, Tokens}

  @type command ::
          {:create_invite, map()}
          | {:revoke_invite, Ecto.UUID.t()}
          | {:accept_invite, Ecto.UUID.t()}
          | {:change_member, Ecto.UUID.t(), map()}
          | {:remove_member, Ecto.UUID.t()}
          | {:create_crew_link, map()}
          | {:revoke_crew_link, Ecto.UUID.t()}
          | {:rotate_crew_link, Ecto.UUID.t()}

  @doc false
  def snapshot(event_id) do
    members =
      Repo.all(
        from member in EventMember,
          join: user in assoc(member, :user),
          where: member.event_id == ^event_id,
          order_by: [user.display_name, member.id],
          select: %{id: member.id, user_id: user.id, name: user.display_name, role: member.role}
      )

    invites =
      Repo.all(
        from invite in EventInvite,
          where: invite.event_id == ^event_id,
          order_by: [desc: invite.inserted_at, desc: invite.id]
      )

    links =
      Repo.all(
        from link in Link,
          where: link.event_id == ^event_id,
          order_by: [desc: link.inserted_at, desc: link.id]
      )

    %{members: members, invites: invites, links: links}
  end

  @doc false
  def actor(%{user_id: user_id}, %Event{id: id, owner_id: user_id}, _members)
      when is_binary(user_id),
      do: %Actor{kind: :owner, user_id: user_id, event_id: id}

  def actor(%{user_id: user_id}, %Event{id: id}, members) when is_binary(user_id) do
    case Enum.find(members, &(&1.user_id == user_id)) do
      nil -> %Actor{kind: :anonymous, user_id: user_id, event_id: id}
      member -> %Actor{kind: member.role, user_id: user_id, event_id: id}
    end
  end

  def actor(_identity, _event, _members), do: %Actor{kind: :anonymous}

  @doc false
  def current_actor(%{user_id: user_id} = identity, event)
      when is_binary(user_id) and user_id != event.owner_id do
    members =
      Repo.all(
        from member in EventMember,
          where: member.event_id == ^event.id and member.user_id == ^user_id
      )

    actor(identity, event, members)
  end

  def current_actor(identity, event), do: actor(identity, event, [])

  @doc "Resolves an active invitation token to a reference for a signed session."
  @spec invite_token(String.t(), DateTime.t()) :: {:ok, map()} | {:error, :invalid_link}
  def invite_token(token, now) do
    with {:ok, digest} <- Tokens.digest(token),
         %EventInvite{} = invite <- Repo.get_by(EventInvite, [token_hash: digest], log: false),
         true <- Tokens.matches?(digest, invite.token_hash) and active?(invite, now) do
      {:ok, Map.take(invite, [:id, :event_id])}
    else
      _ -> {:error, :invalid_link}
    end
  end

  @doc "Returns the public details for an active invitation from a signed session."
  @spec invite_preview(map(), User.t(), DateTime.t()) :: {:ok, map()} | {:error, :invalid_link}
  def invite_preview(%{event_id: event_id, id: id}, user, now) do
    row =
      Repo.one(
        from invite in EventInvite,
          join: event in assoc(invite, :event),
          where: invite.id == ^id and event.id == ^event_id and event.owner_id != ^user.id,
          left_join: member in EventMember,
          on: member.event_id == event.id and member.user_id == ^user.id,
          where: is_nil(member.id),
          select: {invite, event.name}
      )

    case row do
      {invite, name} ->
        if active?(invite, now),
          do: {:ok, %{name: name, role: invite.role}},
          else: {:error, :invalid_link}

      nil ->
        {:error, :invalid_link}
    end
  end

  def invite_preview(_reference, _user, _now), do: {:error, :invalid_link}

  @doc "Resolves an active crew token to a reference for a signed session."
  @spec crew_token(String.t(), DateTime.t()) :: {:ok, Grant.t()} | {:error, :invalid_link}
  def crew_token(token, now) do
    with {:ok, digest} <- Tokens.digest(token),
         %Link{} = link <- Repo.get_by(Link, [token_hash: digest], log: false),
         true <- Tokens.matches?(digest, link.token_hash) and active?(link, now) do
      {:ok, %Grant{event_id: link.event_id, link_id: link.id}}
    else
      _ -> {:error, :invalid_link}
    end
  end

  @doc false
  def active?(row, now), do: state(row, now) == :active

  @doc false
  def state(%{revoked_at: %DateTime{}}, _now), do: :revoked

  def state(row, now) do
    cond do
      not DateTime.before?(now, row.expires_at) -> :expired
      match?(%EventInvite{}, row) and row.uses_count >= row.max_uses -> :used
      true -> :active
    end
  end

  @doc false
  def settings(%{event: event, access: access}, now) do
    invites =
      Enum.map(
        access.invites,
        &present(&1, [:id, :role, :uses_count, :max_uses, :expires_at], now)
      )

    links = Enum.map(access.links, &present(&1, [:id, :view_role, :label, :expires_at], now))

    %{
      id: event.id,
      name: event.name,
      status: event.status,
      rev: event.rev,
      members: access.members,
      invites: invites,
      links: links
    }
  end

  defp present(row, fields, now), do: row |> Map.take(fields) |> Map.put(:status, state(row, now))

  @doc false
  def permission({:accept_invite, _}), do: :accept_invite
  def permission({:create_invite, _}), do: :manage_invites
  def permission({:revoke_invite, _}), do: :manage_invites
  def permission({:create_crew_link, _}), do: :manage_crew_links
  def permission({:revoke_crew_link, _}), do: :manage_crew_links
  def permission({:rotate_crew_link, _}), do: :manage_crew_links
  def permission({:change_member, _, _}), do: :manage_members
  def permission({:remove_member, _}), do: :manage_members
  def permission(_command), do: nil

  @doc false
  def mutate(event, actor, {:create_invite, attrs}, now) do
    {token, digest} = issue()

    invite = %EventInvite{
      event_id: event.id,
      created_by_id: actor.user_id,
      token_hash: digest,
      expires_at: DateTime.add(now, 7, :day)
    }

    with {:ok, _invite} <- invite |> EventInvite.changeset(attrs) |> Repo.insert(log: false) do
      {:ok, token, []}
    end
  end

  def mutate(event, _actor, {:revoke_invite, id}, now), do: revoke(EventInvite, event.id, id, now)
  def mutate(event, _actor, {:revoke_crew_link, id}, now), do: revoke(Link, event.id, id, now)

  def mutate(event, _actor, {:create_crew_link, attrs}, now),
    do: create_link(event.id, attrs, now, [])

  def mutate(event, _actor, {:rotate_crew_link, id}, now) do
    with {:ok, link} <- find(Link, event.id, id),
         {:ok, _, _} <- revoke(Link, event.id, id, now) do
      create_link(event.id, %{view_role: link.view_role, label: link.label}, now, [link.id])
    end
  end

  def mutate(event, actor, {:accept_invite, id}, now) do
    with {:ok, invite} <- find(EventInvite, event.id, id),
         {1, _} <- consume(invite, now),
         {:ok, _member} <- insert_member(event.id, actor.user_id, invite.role) do
      {:ok, nil, []}
    else
      _ -> {:error, :invalid_link}
    end
  end

  def mutate(event, _actor, {:change_member, id, attrs}, _now) do
    with {:ok, member} <- find(EventMember, event.id, id),
         {:ok, _member} <- member |> EventMember.changeset(attrs) |> Repo.update() do
      {:ok, nil, []}
    end
  end

  def mutate(event, _actor, {:remove_member, id}, _now) do
    with {:ok, member} <- find(EventMember, event.id, id),
         {:ok, _member} <- Repo.delete(member) do
      {:ok, nil, []}
    end
  end

  defp create_link(event_id, attrs, now, revoked) do
    {token, digest} = issue()
    link = %Link{event_id: event_id, token_hash: digest, expires_at: DateTime.add(now, 30, :day)}

    with {:ok, _link} <- link |> Link.changeset(attrs) |> Repo.insert(log: false) do
      {:ok, token, revoked}
    end
  end

  defp revoke(schema, event_id, id, now) do
    with {:ok, row} <- find(schema, event_id, id),
         {:ok, _record} <-
           row |> Ecto.Changeset.change(revoked_at: row.revoked_at || now) |> Repo.update() do
      {:ok, nil, if(schema == Link, do: [row.id], else: [])}
    end
  end

  defp find(schema, event_id, id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %{} = row <- Repo.get_by(schema, event_id: event_id, id: id) do
      {:ok, row}
    else
      _ -> {:error, :not_found}
    end
  end

  defp consume(invite, now) do
    active_invite =
      from row in EventInvite,
        where:
          row.id == ^invite.id and is_nil(row.revoked_at) and row.expires_at > ^now and
            row.uses_count < row.max_uses

    Repo.update_all(active_invite, inc: [uses_count: 1], set: [updated_at: now])
  end

  defp insert_member(event_id, user_id, role) do
    %EventMember{event_id: event_id, user_id: user_id}
    |> EventMember.changeset(%{role: role})
    |> Repo.insert()
  end

  defp issue do
    token = Tokens.generate()
    {:ok, digest} = Tokens.digest(token)
    {token, digest}
  end
end
