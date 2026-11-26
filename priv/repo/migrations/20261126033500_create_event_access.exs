# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Repo.Migrations.CreateEventAccess do
  use Ecto.Migration

  def change do
    create table(:event_members, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :event_id, references(:events, type: :binary_id, on_delete: :delete_all), null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :role, :string, null: false
      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:event_members, [:event_id, :user_id])
    create index(:event_members, [:user_id])
    create constraint(:event_members, :member_role, check: "role IN ('controller', 'editor')")

    create table(:event_invites, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :event_id, references(:events, type: :binary_id, on_delete: :delete_all), null: false
      add :created_by_id, references(:users, type: :binary_id, on_delete: :restrict), null: false
      add :role, :string, null: false
      add :token_hash, :binary, null: false
      add :expires_at, :utc_datetime_usec, null: false
      add :revoked_at, :utc_datetime_usec
      add :max_uses, :integer, null: false, default: 10
      add :uses_count, :integer, null: false, default: 0
      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:event_invites, [:token_hash])
    create index(:event_invites, [:event_id])
    create constraint(:event_invites, :invite_role, check: "role IN ('controller', 'editor')")

    create constraint(:event_invites, :invite_uses,
             check: "max_uses > 0 AND uses_count BETWEEN 0 AND max_uses"
           )

    create constraint(:event_invites, :invite_hash_size, check: "octet_length(token_hash) = 32")

    create table(:crew_links, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :event_id, references(:events, type: :binary_id, on_delete: :delete_all), null: false
      add :view_role, :string, null: false
      add :label, :string, size: 60
      add :token_hash, :binary, null: false
      add :expires_at, :utc_datetime_usec, null: false
      add :revoked_at, :utc_datetime_usec
      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:crew_links, [:token_hash])
    create index(:crew_links, [:event_id])

    create constraint(:crew_links, :crew_link_role,
             check: "view_role IN ('panggung', 'talent', 'konsumsi', 'dokumentasi', 'semua')"
           )

    create constraint(:crew_links, :crew_link_hash_size, check: "octet_length(token_hash) = 32")
  end
end
