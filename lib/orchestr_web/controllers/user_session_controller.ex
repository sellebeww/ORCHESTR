# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.UserSessionController do
  use OrchestrWeb, :controller

  alias Orchestr.Accounts
  alias OrchestrWeb.UserAuth

  def create(conn, %{"_action" => "confirmed"} = params) do
    create(conn, params, "Akun berhasil dikonfirmasi.")
  end

  def create(conn, params) do
    create(conn, params, "Selamat datang kembali!")
  end

  # magic link login
  defp create(conn, %{"user" => %{"token" => token} = user_params}, info) when is_binary(token) do
    case Accounts.login_user_by_magic_link(token) do
      {:ok, {user, tokens_to_disconnect}} ->
        UserAuth.disconnect_sessions(tokens_to_disconnect)

        conn
        |> put_flash(:info, info)
        |> UserAuth.log_in_user(user, user_params)

      _ ->
        conn
        |> put_flash(:error, "Tautan masuk tidak valid atau sudah kedaluwarsa.")
        |> redirect(to: ~p"/users/log-in")
    end
  end

  # email + password login
  defp create(conn, %{"user" => %{"email" => email, "password" => password} = user_params}, info)
       when is_binary(email) and is_binary(password) do
    if user = Accounts.get_user_by_email_and_password(email, password) do
      conn
      |> put_flash(:info, info)
      |> UserAuth.log_in_user(user, user_params)
    else
      # In order to prevent user enumeration attacks, don't disclose whether the email is registered.
      conn
      |> put_flash(:error, "Email atau kata sandi salah.")
      |> put_flash(:email, String.slice(email, 0, 160))
      |> redirect(to: ~p"/users/log-in")
    end
  end

  defp create(conn, _params, _info) do
    conn
    |> put_flash(:error, "Permintaan masuk tidak valid.")
    |> redirect(to: ~p"/users/log-in")
  end

  def update_password(conn, %{"user" => user_params} = params) do
    user = conn.assigns.current_scope.user
    true = Accounts.sudo_mode?(user)
    {:ok, {_user, expired_tokens}} = Accounts.update_user_password(user, user_params)

    # disconnect all existing LiveViews with old sessions
    UserAuth.disconnect_sessions(expired_tokens)

    conn
    |> put_session(:user_return_to, ~p"/users/settings")
    |> create(params, "Kata sandi berhasil disimpan.")
  end

  def delete(conn, _params) do
    conn
    |> put_flash(:info, "Anda telah keluar.")
    |> UserAuth.log_out_user()
  end
end
