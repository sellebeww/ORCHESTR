# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Repo do
  use Ecto.Repo,
    otp_app: :orchestr,
    adapter: Ecto.Adapters.Postgres
end
