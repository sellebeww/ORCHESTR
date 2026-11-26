# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
import Config

config :orchestr, :secure_cookies, true

config :orchestr, OrchestrWeb.Endpoint,
  cache_static_manifest: "priv/static/cache_manifest.json",
  force_ssl: [
    rewrite_on: [:x_forwarded_proto],
    exclude: [hosts: ["localhost", "127.0.0.1"]]
  ]

config :swoosh, api_client: Swoosh.ApiClient.Req, local: false
config :logger, level: :info
