# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
[
  import_deps: [:ecto, :ecto_sql, :phoenix],
  subdirectories: ["priv/*/migrations"],
  plugins: [Phoenix.LiveView.HTMLFormatter],
  inputs: [
    "*.{heex,ex,exs}",
    ".credo.exs",
    "{config,lib,test,rel}/**/*.{heex,ex,exs}",
    "priv/*/seeds.exs"
  ]
]
