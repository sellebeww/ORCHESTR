# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.Layouts do
  @moduledoc "Root and account layouts, navigation, and flash messages."
  use OrchestrWeb, :html

  embed_templates "layouts/*"

  @doc "Renders the application layout with navigation and page content."
  attr :flash, :map, required: true
  attr :current_scope, :map, default: nil
  attr :crew, :boolean, default: false
  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <a class="skip-link" href="#main-content">Langsung ke isi</a>
    <header class="site-header">
      <div class="site-header-inner">
        <.link navigate={~p"/"} class="brand">Orchestr</.link>
        <nav :if={!@crew} aria-label="Navigasi utama" class="site-nav">
          <%= if @current_scope do %>
            <.link navigate={~p"/events"}>Acara</.link>
            <.link navigate={~p"/users/settings"} aria-label="Pengaturan akun">
              <span class="account-name">{@current_scope.user.display_name}</span>
            </.link>
            <.link href={~p"/users/log-out"} method="delete">Keluar</.link>
          <% else %>
            <.link navigate={~p"/users/log-in"}>Masuk</.link>
            <.link navigate={~p"/users/register"}>Daftar</.link>
          <% end %>
        </nav>
      </div>
    </header>

    <main id="main-content" class="site-main">
      <.flash_group flash={@flash} />
      {render_slot(@inner_block)}
    </main>

    <footer class="site-footer">© 2026 Vassel Goleyu</footer>
    """
  end

  @doc "Renders informational and error flashes."
  attr :flash, :map, required: true
  attr :id, :string, default: "flash-group"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />
    </div>
    """
  end
end
