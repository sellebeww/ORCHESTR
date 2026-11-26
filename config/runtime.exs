# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
import Config

if System.get_env("PHX_SERVER") do
  config :orchestr, OrchestrWeb.Endpoint, server: true
end

if config_env() in [:dev, :prod] do
  config :orchestr, OrchestrWeb.Endpoint,
    http: [port: String.to_integer(System.get_env("PORT", "4000"))]
end

if config_env() in [:dev, :test] do
  if database_url = System.get_env("DATABASE_URL") do
    config :orchestr, Orchestr.Repo, url: database_url
  end

  config :orchestr, OrchestrWeb.Endpoint,
    secret_key_base:
      System.get_env("SECRET_KEY_BASE") || Base.encode64(:crypto.strong_rand_bytes(64))
end

if config_env() == :dev do
  config :orchestr, OrchestrWeb.Endpoint,
    live_reload: [
      patterns: [
        ~r"priv/static/.*\.(js|css|png|jpeg|jpg|gif|svg)$",
        ~r"priv/gettext/.*\.po$",
        ~r"lib/orchestr_web/router\.ex$",
        ~r"lib/orchestr_web/(controllers|live|components)/.*\.(ex|heex)$"
      ]
    ]
end

if config_env() == :prod do
  database_url = System.fetch_env!("DATABASE_URL")
  secret_key_base = System.fetch_env!("SECRET_KEY_BASE")
  host = System.fetch_env!("PHX_HOST")
  scheme = System.get_env("PHX_SCHEME", "https")

  if byte_size(secret_key_base) < 64 do
    raise "SECRET_KEY_BASE minimal 64 karakter. Jalankan mix phx.gen.secret."
  end

  case scheme do
    "https" -> :ok
    "http" when host in ["localhost", "127.0.0.1"] -> :ok
    _ -> raise "Gunakan PHX_SCHEME=https di luar localhost."
  end

  public_port = System.get_env("PHX_PUBLIC_PORT")

  public_port =
    if public_port in [nil, ""],
      do: URI.default_port(scheme),
      else: String.to_integer(public_port)

  origin = URI.to_string(%URI{scheme: scheme, host: host, port: public_port})

  config :orchestr, Orchestr.Repo,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE", "10"))

  config :orchestr, OrchestrWeb.Endpoint,
    url: [host: host, port: public_port, scheme: scheme],
    http: [ip: {0, 0, 0, 0}],
    check_origin: [origin],
    secret_key_base: secret_key_base

  postmark_key = System.get_env("POSTMARK_API_KEY")
  from = System.get_env("MAIL_FROM")

  if postmark_key not in [nil, ""] and from not in [nil, ""] do
    config :orchestr, Orchestr.Mailer, adapter: Swoosh.Adapters.Postmark, api_key: postmark_key
    config :orchestr, :mail_from, from
  else
    config :swoosh, local: true
  end
end
