# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.EventMember do
  @moduledoc "A user's role in an event they do not own."

  use Ecto.Schema
  import Ecto.Changeset

  alias Orchestr.Accounts.User
  alias Orchestr.Clock
  alias Orchestr.Events.Event

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec, autogenerate: {Clock, :now, []}]
  @type t :: %__MODULE__{}

  schema "event_members" do
    field :role, Ecto.Enum, values: [:controller, :editor]
    belongs_to :event, Event
    belongs_to :user, User
    timestamps()
  end

  @doc "Validates the editable membership role."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(member, attrs) do
    member
    |> cast(attrs, [:role])
    |> validate_required([:event_id, :user_id, :role])
    |> foreign_key_constraint(:event_id)
    |> foreign_key_constraint(:user_id)
    |> unique_constraint([:event_id, :user_id])
  end
end
