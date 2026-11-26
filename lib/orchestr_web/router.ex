# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.Router do
  use OrchestrWeb, :router

  import OrchestrWeb.UserAuth

  @browser_headers %{
    "content-security-policy" =>
      "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'",
    "referrer-policy" => "no-referrer",
    "x-frame-options" => "DENY"
  }

  pipeline :html_page do
    plug :put_secure_browser_headers, @browser_headers
    plug :accepts, ["html"]
  end

  pipeline :report_download do
    plug :put_secure_browser_headers, @browser_headers
    plug :accepts, ["csv", "html"]
  end

  pipeline :browser do
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {OrchestrWeb.Layouts, :root}

    plug :protect_from_forgery
    plug :fetch_current_scope_for_user
  end

  pipeline :login_attempt do
    plug OrchestrWeb.Plugs.RateLimit, bucket: :login
  end

  scope "/", OrchestrWeb do
    get "/healthz", HealthController, :show
  end

  scope "/", OrchestrWeb do
    pipe_through [:html_page, :browser]

    get "/", PageController, :home
    get "/tautan-tidak-tersedia", AccessLinkController, :neutral
    get "/join/:token", AccessLinkController, :invite
    get "/c/name/:id", AccessLinkController, :crew_name
    post "/c/name/:id", AccessLinkController, :save_crew_name
    get "/c/view/:id/print", RundownDocumentController, :crew_print
    get "/c/view/:id/snapshot.html", RundownDocumentController, :crew_snapshot
    get "/c/:token/print", RundownDocumentController, :token_print
    get "/c/:token/snapshot.html", RundownDocumentController, :token_snapshot
    get "/c/:token", AccessLinkController, :crew

    live_session :crew do
      live "/c/view/:id", CrewLive, :show
    end
  end

  if Application.compile_env(:orchestr, :dev_routes) do
    scope "/dev" do
      pipe_through [:html_page, :browser]

      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  scope "/", OrchestrWeb do
    pipe_through [:report_download, :browser, :require_authenticated_user]

    get "/events/:id/report.csv", ReportCSVController, :show
  end

  ## Authentication routes

  scope "/", OrchestrWeb do
    pipe_through [:html_page, :browser, :require_authenticated_user]

    get "/events/:id/print", RundownDocumentController, :member_print
    get "/events/:id/snapshot.html", RundownDocumentController, :member_snapshot

    live_session :require_authenticated_user,
      on_mount: [{OrchestrWeb.UserAuth, :require_authenticated}] do
      live "/events", EventIndexLive, :index
      live "/events/new", EventNewLive, :new
      live "/events/:id", RundownLive, :show
      live "/events/:id/run", RunLive, :show
      live "/events/:id/report", ReportLive, :show
      live "/events/:id/settings", EventSettingsLive, :show
      live "/users/settings", UserLive.Settings, :edit
      live "/users/settings/confirm-email/:token", UserLive.Settings, :confirm_email
    end

    get "/join", AccessLinkController, :preview
    post "/join", AccessLinkController, :accept
    post "/users/update-password", UserSessionController, :update_password
  end

  scope "/", OrchestrWeb do
    pipe_through [:html_page, :browser]

    live_session :current_user,
      on_mount: [{OrchestrWeb.UserAuth, :mount_current_scope}] do
      live "/users/register", UserLive.Registration, :new
      live "/users/log-in", UserLive.Login, :new

      scope "/" do
        pipe_through :login_attempt
        live "/users/log-in/:token", UserLive.Confirmation, :new
      end
    end

    delete "/users/log-out", UserSessionController, :delete
  end

  scope "/", OrchestrWeb do
    pipe_through [:html_page, :browser, :login_attempt]
    post "/users/log-in", UserSessionController, :create
  end
end
