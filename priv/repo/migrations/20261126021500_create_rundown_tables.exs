# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Repo.Migrations.CreateRundownTables do
  use Ecto.Migration

  def change do
    create table(:events, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :owner_id, references(:users, type: :binary_id, on_delete: :restrict), null: false
      add :name, :string, size: 120, null: false
      add :starts_at, :utc_datetime_usec, null: false
      add :timezone, :string, null: false, default: "Asia/Jakarta"
      add :venue, :string, size: 120
      add :status, :string, null: false, default: "draft"
      add :live_started_at, :utc_datetime_usec
      add :finished_at, :utc_datetime_usec
      add :rev, :integer, null: false, default: 0
      add :evaluation_notes, :text

      timestamps(type: :utc_datetime_usec)
    end

    create index(:events, [:owner_id, :starts_at])

    create table(:rundown_items, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :event_id, references(:events, type: :binary_id, on_delete: :delete_all), null: false
      add :position, :integer, null: false
      add :title, :string, size: 120, null: false
      add :planned_duration_seconds, :integer, null: false
      add :person_in_charge, :string, size: 80
      add :notes, :text
      add :role_notes, :map, null: false, default: %{}
      add :audiences, {:array, :string}, null: false, default: []
      add :status, :string, null: false, default: "pending"
      add :actual_started_at, :utc_datetime_usec
      add :actual_ended_at, :utc_datetime_usec
      add :run_note, :text
      add :baseline_start_at, :utc_datetime_usec
      add :baseline_duration_seconds, :integer
      add :added_while_live, :boolean, null: false, default: false

      timestamps(type: :utc_datetime_usec)
    end

    execute(
      """
      ALTER TABLE rundown_items ADD CONSTRAINT rundown_items_event_id_position_key
      UNIQUE (event_id, position) DEFERRABLE INITIALLY IMMEDIATE
      """,
      "ALTER TABLE rundown_items DROP CONSTRAINT rundown_items_event_id_position_key"
    )

    create constraint(:rundown_items, :rundown_items_position_positive, check: "position >= 1")

    create constraint(:rundown_items, :rundown_items_duration_range,
             check: "planned_duration_seconds BETWEEN 10 AND 43200"
           )

    create index(:rundown_items, [:event_id, :status])

    create unique_index(:rundown_items, [:event_id],
             name: :rundown_items_one_running_index,
             where: "status = 'running'"
           )

    create table(:run_logs, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :event_id, references(:events, type: :binary_id, on_delete: :restrict), null: false
      add :item_id, :binary_id
      add :kind, :string, null: false
      add :at, :utc_datetime_usec, null: false
      add :actor_user_id, references(:users, type: :binary_id, on_delete: :restrict), null: false
      add :group_id, :binary_id, null: false
      add :payload, :map, null: false, default: %{}
      add :rev_after, :integer, null: false
    end

    create index(:run_logs, [:event_id, :at])
  end
end
