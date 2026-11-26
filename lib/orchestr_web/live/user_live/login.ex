# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.UserLive.Login do
  use OrchestrWeb, :live_view

  alias Orchestr.Accounts
  alias Orchestr.RateLimiter

  @dev_mailbox Application.compile_env(:orchestr, :dev_routes, false)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="account-card space-y-4">
        <div class="text-center">
          <.header>
            Masuk
            <:subtitle>
              <%= if @current_scope do %>
                Masuk kembali untuk mengubah pengaturan akun.
              <% else %>
                Belum punya akun? <.link
                  navigate={~p"/users/register"}
                  class="font-semibold text-brand hover:underline"
                  phx-no-format
                >Daftar</.link>.
              <% end %>
            </:subtitle>
          </.header>
        </div>

        <div :if={@dev_mailbox} class="alert alert-info">
          <.icon name="hero-information-circle" class="size-6 shrink-0" />
          <div>
            <p>
              Untuk pengembangan, buka <.link href="/dev/mailbox">kotak masuk lokal</.link>.
            </p>
          </div>
        </div>

        <.form
          :let={f}
          for={@form}
          id="login_form_magic"
          action={~p"/users/log-in"}
          phx-submit="submit_magic"
        >
          <.input
            readonly={!!@current_scope}
            field={f[:email]}
            type="email"
            label="Email"
            autocomplete="username"
            spellcheck="false"
            required
            phx-mounted={JS.focus()}
          />
          <.button class="btn btn-primary w-full">
            Kirim tautan masuk
          </.button>
        </.form>

        <p class="text-sm font-semibold">Atau masuk dengan kata sandi</p>

        <.form
          :let={f}
          for={@form}
          id="login_form_password"
          action={~p"/users/log-in"}
          phx-submit="submit_password"
          phx-trigger-action={@trigger_submit}
        >
          <.input
            readonly={!!@current_scope}
            field={f[:email]}
            type="email"
            label="Email"
            autocomplete="username"
            spellcheck="false"
            required
          />
          <.input
            field={@form[:password]}
            type="password"
            label="Kata sandi"
            autocomplete="current-password"
            spellcheck="false"
          />
          <.button class="btn btn-primary w-full" name={@form[:remember_me].name} value="true">
            Masuk dan ingat perangkat ini
          </.button>
          <.button class="btn btn-secondary w-full mt-2">
            Masuk sekali ini
          </.button>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    email =
      Phoenix.Flash.get(socket.assigns.flash, :email) ||
        get_in(socket.assigns, [:current_scope, Access.key(:user), Access.key(:email)])

    form = to_form(%{"email" => email}, as: "user")
    peer = get_connect_info(socket, :peer_data) || %{}
    address = Map.get(peer, :address, {0, 0, 0, 0})

    {:ok,
     assign(socket,
       form: form,
       trigger_submit: false,
       address: address,
       dev_mailbox: @dev_mailbox,
       page_title: "Masuk"
     )}
  end

  @impl true
  def handle_event("submit_password", _params, socket) do
    {:noreply, assign(socket, :trigger_submit, true)}
  end

  def handle_event("submit_magic", %{"user" => %{"email" => email}}, socket)
      when is_binary(email) do
    case RateLimiter.check(:login, socket.assigns.address) do
      {:allow, _count} ->
        if user = Accounts.get_user_by_email(email) do
          Accounts.deliver_login_instructions(user, &url(~p"/users/log-in/#{&1}"))
        end

        {:noreply,
         socket
         |> put_flash(:info, "Jika email terdaftar, tautan masuk akan dikirim.")
         |> push_navigate(to: ~p"/users/log-in")}

      {:deny, _retry_after} ->
        {:noreply, put_flash(socket, :error, "Terlalu banyak percobaan. Coba lagi nanti.")}
    end
  end
end
