# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :orchestr, :scopes,
  user: [
    default: true,
    module: Orchestr.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :binary_id,
    schema_table: :users,
    test_data_fixture: Orchestr.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :orchestr,
  ecto_repos: [Orchestr.Repo],
  event_idle_timeout_ms: 1_800_000,
  live_event_idle_timeout_ms: 21_600_000,
  resync_interval_ms: 30_000,
  undo_window_seconds: 120,
  report_tolerance_seconds: 60,
  rate_limits: %{login: {60_000, 20}, crew: {60_000, 60}, join: {60_000, 30}},
  generators: [timestamp_type: :utc_datetime_usec, binary_id: true]

# Configure the endpoint
config :orchestr, OrchestrWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: OrchestrWeb.ErrorHTML, json: OrchestrWeb.ErrorJSON],
    layout: false,
    log: false
  ],
  pubsub_server: Orchestr.PubSub,
  live_view: [signing_salt: "CUKzzYLc"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :orchestr, Orchestr.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  orchestr: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.3",
  orchestr: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

config :phoenix, :filter_parameters, [
  "token",
  "password",
  "invite",
  "secret",
  "email",
  "url",
  "session",
  "redirect"
]

config :gettext, default_locale: "id"

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
