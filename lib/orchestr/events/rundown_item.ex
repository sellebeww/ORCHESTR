# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.RundownItem do
  @moduledoc "A scheduled item with planned and actual timing."

  use Ecto.Schema
  import Ecto.Changeset

  alias Orchestr.Clock
  alias Orchestr.Events.Event

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec, autogenerate: {Clock, :now, []}]

  @roles [:panggung, :talent, :konsumsi, :dokumentasi]
  @role_keys Enum.map(@roles, &Atom.to_string/1)

  @type t :: %__MODULE__{}

  schema "rundown_items" do
    field :position, :integer
    field :title, :string
    field :planned_duration_seconds, :integer
    field :duration_minutes, :integer, virtual: true
    field :duration_seconds, :integer, virtual: true
    field :person_in_charge, :string
    field :notes, :string
    field :role_notes, :map, default: %{}
    field :audiences, {:array, Ecto.Enum}, values: @roles, default: []
    field :status, Ecto.Enum, values: [:pending, :running, :done, :skipped], default: :pending
    field :actual_started_at, :utc_datetime_usec
    field :actual_ended_at, :utc_datetime_usec
    field :run_note, :string
    field :baseline_start_at, :utc_datetime_usec
    field :baseline_duration_seconds, :integer
    field :added_while_live, :boolean, default: false

    belongs_to :event, Event

    timestamps()
  end

  @doc "Returns the four roles accepted in rundown audience fields."
  @spec roles() :: [atom()]
  def roles, do: @roles

  @doc "Validates user-editable item details."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(item, attrs) do
    item
    |> cast(attrs, [
      :title,
      :planned_duration_seconds,
      :duration_minutes,
      :duration_seconds,
      :person_in_charge,
      :notes,
      :role_notes,
      :audiences
    ])
    |> update_change(:title, &(&1 && String.trim(&1)))
    |> cast_duration(attrs)
    |> normalize_role_fields()
    |> validate_required([:title, :planned_duration_seconds])
    |> validate_length(:title, max: 120, count: :codepoints)
    |> validate_length(:person_in_charge, max: 80, count: :codepoints)
    |> validate_length(:notes, max: 1000)
    |> validate_number(:planned_duration_seconds,
      greater_than_or_equal_to: 10,
      less_than_or_equal_to: 43_200
    )
    |> validate_change(:role_notes, &validate_role_notes/2)
    |> check_constraint(:planned_duration_seconds, name: :rundown_items_duration_range)
    |> foreign_key_constraint(:event_id)
  end

  @doc "Validates a run note separately from planned details."
  @spec run_note_changeset(t(), map()) :: Ecto.Changeset.t()
  def run_note_changeset(item, attrs) do
    item |> cast(attrs, [:run_note]) |> validate_length(:run_note, max: 300)
  end

  defp cast_duration(changeset, attrs) do
    if Enum.any?([:duration_minutes, :duration_seconds], &param_present?(attrs, &1)) do
      changeset
      |> validate_required([:duration_minutes, :duration_seconds])
      |> validate_number(:duration_minutes, greater_than_or_equal_to: 0)
      |> validate_number(:duration_seconds, greater_than_or_equal_to: 0, less_than: 60)
      |> put_duration()
    else
      changeset
    end
  end

  defp put_duration(%{valid?: true} = changeset) do
    total = get_field(changeset, :duration_minutes) * 60 + get_field(changeset, :duration_seconds)
    put_change(changeset, :planned_duration_seconds, total)
  end

  defp put_duration(changeset), do: changeset

  defp param_present?(attrs, key),
    do: Map.has_key?(attrs, key) or Map.has_key?(attrs, Atom.to_string(key))

  defp normalize_role_fields(changeset) do
    changeset
    |> update_change(:role_notes, &normalize_role_notes/1)
    |> update_change(:audiences, &Enum.uniq(&1 || []))
  end

  defp normalize_role_notes(nil), do: %{}

  defp normalize_role_notes(notes) do
    notes
    |> Map.new(fn {key, value} ->
      key = if key in @roles, do: Atom.to_string(key), else: key
      {key, value}
    end)
    |> Map.reject(fn {key, value} -> key in @role_keys and value in [nil, ""] end)
  end

  defp validate_role_notes(:role_notes, notes) do
    if Enum.all?(notes, fn {role, note} ->
         role in @role_keys and is_binary(note) and String.valid?(note) and
           String.length(note) <= 500
       end) do
      []
    else
      [role_notes: "harus memakai peran yang valid dengan maksimal 500 karakter per catatan"]
    end
  end
end
