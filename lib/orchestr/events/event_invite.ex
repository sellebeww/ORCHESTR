# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.EventInvite do
  @moduledoc "A revocable invitation to join a specific event role."

  use Ecto.Schema
  import Ecto.Changeset

  alias Orchestr.Accounts.User
  alias Orchestr.Clock
  alias Orchestr.Events.Event

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec, autogenerate: {Clock, :now, []}]
  @type t :: %__MODULE__{}

  schema "event_invites" do
    field :role, Ecto.Enum, values: [:controller, :editor]
    field :token_hash, :binary, redact: true
    field :expires_at, :utc_datetime_usec
    field :revoked_at, :utc_datetime_usec
    field :max_uses, :integer, default: 10
    field :uses_count, :integer, default: 0
    belongs_to :event, Event
    belongs_to :created_by, User
    timestamps()
  end

  @doc "Validates invitation metadata against its supported role and use limit."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(invite, attrs) do
    invite
    |> cast(attrs, [:role, :max_uses])
    |> validate_required([:event_id, :created_by_id, :role, :token_hash, :expires_at, :max_uses])
    |> validate_number(:max_uses, greater_than: 0, less_than_or_equal_to: 10)
    |> unique_constraint(:token_hash)
    |> foreign_key_constraint(:event_id)
    |> foreign_key_constraint(:created_by_id)
  end
end
