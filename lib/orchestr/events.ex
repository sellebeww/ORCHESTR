# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events do
  @moduledoc "The public event and rundown API."

  import Ecto.Query

  alias Orchestr.Accounts.User
  alias Orchestr.Clock
  alias Orchestr.Crew.Grant
  alias Orchestr.Crew.View, as: CrewView
  alias Orchestr.Events.{Access, Actor, Commands, Event, EventMember, EventServer, Policy, View}
  alias Orchestr.Repo

  @doc "Lists events owned by or shared with the user, most recent planned start first."
  @spec list_events_for(User.t()) :: [Event.t()]
  def list_events_for(%User{id: user_id}) when is_binary(user_id) do
    Repo.all(
      from event in Event,
        left_join: member in EventMember,
        on: member.event_id == event.id and member.user_id == ^user_id,
        where: event.owner_id == ^user_id or not is_nil(member.id),
        order_by: [desc: event.starts_at, asc: event.id]
    )
  end

  @doc "Validates the form used to create an event."
  @spec change_event(Event.t(), map()) :: Ecto.Changeset.t()
  def change_event(event, attrs \\ %{}), do: Event.changeset(event, attrs)

  @doc "Creates a draft for the signed-in owner."
  @spec create_event(User.t(), map()) ::
          {:ok, Event.t()} | {:error, Ecto.Changeset.t() | :forbidden}
  def create_event(%User{id: user_id} = user, attrs) do
    if Policy.can?(Actor.owner(user), :create_event, nil) do
      %Event{owner_id: user_id}
      |> change_event(attrs)
      |> Repo.insert()
    else
      {:error, :forbidden}
    end
  end

  @doc "Loads an event and its ordered items or raises if the user cannot view it."
  @spec get_event_for!(User.t(), Ecto.UUID.t()) :: Event.t()
  def get_event_for!(%User{id: user_id}, id) when is_binary(user_id) do
    case Ecto.UUID.cast(id) do
      {:ok, id} ->
        Repo.one!(
          from event in Event,
            left_join: item in assoc(event, :items),
            left_join: member in EventMember,
            on: member.event_id == event.id and member.user_id == ^user_id,
            where: event.id == ^id and (event.owner_id == ^user_id or not is_nil(member.id)),
            order_by: item.position,
            preload: [items: item]
        )

      :error ->
        raise Ecto.NoResultsError, queryable: Event
    end
  end

  @doc "Runs an authorized command through the event's process."
  @spec run(Ecto.UUID.t(), User.t() | Actor.t(), Commands.command(), keyword()) ::
          {:ok, non_neg_integer() | String.t() | :deleted} | {:error, Commands.reason()}
  def run(event_id, identity, command, opts \\ [])

  def run(event_id, %User{} = user, command, opts),
    do: run(event_id, Actor.owner(user), command, opts)

  def run(event_id, %Actor{} = actor, command, opts),
    do: EventServer.run(event_id, actor, command, opts)

  @doc "Returns the current event view for an authorized member."
  @spec view(Ecto.UUID.t(), User.t() | Actor.t() | Grant.t()) ::
          {:ok, View.t() | CrewView.t()} | {:error, atom()}
  def view(event_id, %User{} = user), do: view(event_id, Actor.owner(user))
  def view(event_id, %Actor{} = actor), do: EventServer.view(event_id, actor)
  def view(event_id, %Grant{} = grant), do: EventServer.view(event_id, grant)

  @doc "Returns sanitized event settings to its owner."
  @spec settings(Ecto.UUID.t(), User.t()) :: {:ok, map()} | {:error, atom()}
  def settings(event_id, %User{} = user), do: EventServer.settings(event_id, Actor.owner(user))

  @doc "Resolves an invitation credential for the current browser."
  @spec invite_reference(String.t()) :: {:ok, map()} | {:error, :invalid_link}
  def invite_reference(token), do: Access.invite_token(token, Clock.now())

  @doc "Previews a pending invitation from a signed session."
  @spec preview_invite(map(), User.t()) :: {:ok, map()} | {:error, :invalid_link}
  def preview_invite(reference, %User{} = user),
    do: Access.invite_preview(reference, user, Clock.now())

  @doc "Accepts a pending invitation previously verified for the browser."
  @spec accept_invite(map(), User.t()) :: {:ok, Ecto.UUID.t()} | {:error, :invalid_link}
  def accept_invite(%{id: id, event_id: event_id}, %User{} = user) do
    case run(event_id, user, {:accept_invite, id}) do
      {:ok, _rev} -> {:ok, event_id}
      {:error, _reason} -> {:error, :invalid_link}
    end
  end

  def accept_invite(_reference, _user), do: {:error, :invalid_link}

  @doc "Verifies a crew credential for the browser."
  @spec crew_grant(String.t()) :: {:ok, Grant.t()} | {:error, :invalid_link}
  def crew_grant(token), do: Access.crew_token(token, Clock.now())

  @doc "Returns the revocation topic for a crew link."
  @spec crew_topic(Ecto.UUID.t()) :: String.t()
  def crew_topic(link_id), do: "crew_link:#{link_id}"

  @doc "Returns the metadata-only PubSub topic for an event."
  @spec topic(Ecto.UUID.t()) :: String.t()
  def topic(event_id), do: "event:#{event_id}"
end
