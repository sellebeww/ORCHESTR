# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.RunLog do
  @moduledoc "An append-only record of a timing action."

  use Ecto.Schema
  import Ecto.Changeset

  alias Orchestr.Accounts.User
  alias Orchestr.Events.Event

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "run_logs" do
    field :item_id, :binary_id

    field :kind, Ecto.Enum,
      values: [
        :event_started,
        :item_started,
        :item_finished,
        :item_skipped,
        :undo,
        :event_finished
      ]

    field :at, :utc_datetime_usec
    field :group_id, :binary_id
    field :payload, :map, default: %{}
    field :rev_after, :integer

    belongs_to :event, Event
    belongs_to :actor_user, User
  end

  @doc "Validates a new log entry."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(log, attrs) do
    log
    |> cast(attrs, [
      :event_id,
      :item_id,
      :kind,
      :at,
      :actor_user_id,
      :group_id,
      :payload,
      :rev_after
    ])
    |> validate_required([:event_id, :kind, :at, :actor_user_id, :group_id, :rev_after])
    |> validate_number(:rev_after, greater_than: 0)
    |> foreign_key_constraint(:event_id)
    |> foreign_key_constraint(:actor_user_id)
  end
end
