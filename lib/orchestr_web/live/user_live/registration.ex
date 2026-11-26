# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.UserLive.Registration do
  use OrchestrWeb, :live_view

  alias Orchestr.{Accounts, RateLimiter}

  @registration_message "Periksa email Anda untuk melanjutkan. Jika sudah punya akun, gunakan halaman masuk."

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="account-card space-y-4">
        <.header>
          Daftar
          <:subtitle>
            Sudah punya akun? <.link navigate={~p"/users/log-in"}>Masuk</.link>.
          </:subtitle>
        </.header>

        <.form
          for={@form}
          id="registration_form"
          phx-submit="save"
          phx-change="validate"
          class="space-y-3"
        >
          <.input
            field={@form[:display_name]}
            label="Nama tampilan"
            maxlength="60"
            autocomplete="nickname"
            required
          />
          <.input
            field={@form[:email]}
            type="email"
            label="Email"
            autocomplete="username"
            spellcheck="false"
            required
          />

          <.button phx-disable-with="Membuat akun…" class="btn btn-primary w-full">
            Buat akun
          </.button>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, %{assigns: %{current_scope: %{user: user}}} = socket)
      when not is_nil(user) do
    {:ok, redirect(socket, to: OrchestrWeb.UserAuth.signed_in_path(socket))}
  end

  def mount(_params, _session, socket) do
    changeset = Accounts.change_user_registration(%{}, validate_unique: false)
    peer = get_connect_info(socket, :peer_data) || %{}
    address = Map.get(peer, :address, {0, 0, 0, 0})

    {:ok, socket |> assign(page_title: "Daftar", address: address) |> assign_form(changeset),
     temporary_assigns: [form: nil]}
  end

  @impl true
  def handle_event("save", %{"user" => user_params}, socket) when is_map(user_params) do
    case RateLimiter.check(:login, socket.assigns.address) do
      {:allow, _count} ->
        register(socket, user_params)

      {:deny, _retry_after} ->
        {:noreply, put_flash(socket, :error, "Terlalu banyak percobaan. Coba lagi nanti.")}
    end
  end

  def handle_event("validate", %{"user" => user_params}, socket) when is_map(user_params) do
    changeset = Accounts.change_user_registration(user_params, validate_unique: false)
    {:noreply, assign_form(socket, Map.put(changeset, :action, :validate))}
  end

  def handle_event(_event, _params, socket),
    do: {:noreply, put_flash(socket, :error, "Permintaan pendaftaran tidak valid.")}

  defp register(socket, user_params) do
    case Accounts.register_user(user_params) do
      {:ok, user} ->
        Accounts.deliver_login_instructions(user, &url(~p"/users/log-in/#{&1}"))
        registration_received(socket)

      {:error, %Ecto.Changeset{} = changeset} ->
        if duplicate_email?(changeset.errors) do
          registration_received(socket)
        else
          {:noreply, assign_form(socket, changeset)}
        end
    end
  end

  defp duplicate_email?(errors) do
    Enum.any?(Keyword.get_values(errors, :email), fn {_message, options} ->
      options[:constraint] == :unique or options[:validation] == :unsafe_unique
    end)
  end

  defp registration_received(socket),
    do:
      {:noreply,
       socket |> put_flash(:info, @registration_message) |> push_navigate(to: ~p"/users/log-in")}

  defp assign_form(socket, %Ecto.Changeset{} = changeset) do
    assign(socket, form: to_form(changeset, as: "user"))
  end
end
