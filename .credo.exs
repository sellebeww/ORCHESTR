# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
%{
  configs: [
    %{
      name: "default",
      strict: true,
      files: %{included: ["mix.exs", "config/", "lib/", "test/", "priv/repo/", "rel/"]}
    }
  ]
}
