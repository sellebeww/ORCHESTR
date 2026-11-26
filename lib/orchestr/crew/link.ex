# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Crew.Link do
  @moduledoc "A revocable bearer link for one crew view."

  use Ecto.Schema
  import Ecto.Changeset

  alias Orchestr.Clock
  alias Orchestr.Events.{Event, RundownItem}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec, autogenerate: {Clock, :now, []}]
  @roles [:semua | RundownItem.roles()]
  @type t :: %__MODULE__{}

  schema "crew_links" do
    field :view_role, Ecto.Enum, values: @roles
    field :label, :string
    field :token_hash, :binary, redact: true
    field :expires_at, :utc_datetime_usec
    field :revoked_at, :utc_datetime_usec
    belongs_to :event, Event
    timestamps()
  end

  @doc "Returns the supported crew link roles."
  @spec roles() :: [atom()]
  def roles, do: @roles

  @doc "Validates the crew link role and optional label."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(link, attrs) do
    link
    |> cast(attrs, [:view_role, :label])
    |> validate_required([:event_id, :view_role, :token_hash, :expires_at])
    |> validate_length(:label, max: 60, count: :codepoints)
    |> unique_constraint(:token_hash)
    |> foreign_key_constraint(:event_id)
  end
end
