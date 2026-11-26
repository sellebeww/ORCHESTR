# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Repo.Migrations.IndexRunLogRevisions do
  use Ecto.Migration

  def change do
    create index(:run_logs, [:event_id, :rev_after])
  end
end
