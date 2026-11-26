# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.Event do
  @moduledoc "An event and its original starting time."

  use Ecto.Schema
  import Ecto.Changeset

  alias Orchestr.Accounts.User
  alias Orchestr.Clock
  alias Orchestr.Events.RundownItem

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec, autogenerate: {Clock, :now, []}]

  @type t :: %__MODULE__{}

  schema "events" do
    field :name, :string
    field :starts_at, :utc_datetime_usec
    field :local_start, :string, virtual: true
    field :timezone, :string, default: "Asia/Jakarta"
    field :venue, :string
    field :status, Ecto.Enum, values: [:draft, :live, :finished], default: :draft
    field :live_started_at, :utc_datetime_usec
    field :finished_at, :utc_datetime_usec
    field :rev, :integer, default: 0
    field :evaluation_notes, :string

    belongs_to :owner, User
    has_many :items, RundownItem

    timestamps()
  end

  @doc "Validates editable event details and converts a local date-time to UTC."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(event, attrs) do
    event
    |> cast(attrs, [:name, :starts_at, :local_start, :timezone, :venue])
    |> update_change(:name, &(&1 && String.trim(&1)))
    |> validate_required([:name, :timezone])
    |> validate_length(:name, max: 120, count: :codepoints)
    |> validate_length(:venue, max: 120, count: :codepoints)
    |> validate_change(:timezone, &validate_timezone/2)
    |> cast_local_start(attrs)
    |> foreign_key_constraint(:owner_id)
  end

  @doc "Validates the report's evaluation notes."
  @spec evaluation_changeset(t(), map()) :: Ecto.Changeset.t()
  def evaluation_changeset(event, attrs) do
    event
    |> cast(attrs, [:evaluation_notes])
    |> validate_length(:evaluation_notes, max: 4000)
  end

  @doc "Returns a bounded ASCII slug for event attachments."
  @spec filename_slug(String.t()) :: String.t()
  def filename_slug(name) do
    slug =
      name
      |> String.downcase()
      |> String.normalize(:nfd)
      |> String.replace(~r/\p{M}/u, "")
      |> String.replace(~r/[^a-z0-9]+/, "-")
      |> String.slice(0, 60)
      |> String.trim("-")

    if slug == "", do: "acara", else: slug
  end

  defp validate_timezone(:timezone, value) do
    case DateTime.shift_zone(~U[2026-01-01 00:00:00Z], value) do
      {:ok, _} -> []
      {:error, _} -> [timezone: "tidak ditemukan dalam daftar zona waktu IANA"]
    end
  end

  defp cast_local_start(changeset, attrs) do
    if Map.has_key?(attrs, :local_start) or Map.has_key?(attrs, "local_start") do
      cast_local_start(
        changeset,
        get_field(changeset, :local_start),
        get_field(changeset, :timezone)
      )
    else
      validate_required(changeset, [:starts_at])
    end
  end

  defp cast_local_start(changeset, nil, _zone), do: validate_required(changeset, [:local_start])
  defp cast_local_start(changeset, _local, nil), do: changeset

  defp cast_local_start(changeset, local, zone) do
    local = if byte_size(local) == 16, do: local <> ":00", else: local

    with {:ok, naive} <- NaiveDateTime.from_iso8601(local),
         {:ok, zoned} <- DateTime.from_naive(naive, zone),
         {:ok, utc} <- DateTime.shift_zone(zoned, "Etc/UTC"),
         {:ok, utc} <- Ecto.Type.cast(:utc_datetime_usec, utc) do
      put_change(changeset, :starts_at, utc)
    else
      {:ambiguous, _, _} ->
        add_error(changeset, :local_start, "ambigu saat perubahan zona waktu")

      {:gap, _, _} ->
        add_error(changeset, :local_start, "tidak tersedia saat perubahan zona waktu")

      {:error, _} ->
        add_error(changeset, :local_start, "tanggal, jam, atau zona waktu tidak valid")
    end
  end
end
