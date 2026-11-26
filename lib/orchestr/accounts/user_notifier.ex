# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Accounts.UserNotifier do
  @moduledoc "Delivers the email messages required by account authentication."

  import Swoosh.Email

  alias Orchestr.Accounts.User
  alias Orchestr.Mailer

  @doc "Sends a link to confirm an email address change."
  def deliver_update_email_instructions(user, url) do
    deliver(user.email, "Konfirmasi perubahan email", """
    Buka tautan ini untuk mengonfirmasi perubahan alamat email akun Orchestr Anda:

    #{url}

    Abaikan email ini jika Anda tidak meminta perubahan.
    """)
  end

  @doc "Sends a link to confirm a new account or sign in to an existing account."
  def deliver_login_instructions(%User{confirmed_at: nil} = user, url) do
    deliver(user.email, "Konfirmasi akun Orchestr", """
    Buka tautan ini untuk mengonfirmasi akun Orchestr Anda:

    #{url}

    Abaikan email ini jika Anda tidak membuat akun.
    """)
  end

  def deliver_login_instructions(%User{} = user, url) do
    deliver(user.email, "Tautan masuk Orchestr", """
    Buka tautan ini untuk masuk ke akun Orchestr Anda:

    #{url}

    Abaikan email ini jika Anda tidak meminta tautan masuk.
    """)
  end

  defp deliver(recipient, subject, body) do
    sender = Application.get_env(:orchestr, :mail_from, "no-reply@orchestr.invalid")

    email =
      new()
      |> to(recipient)
      |> from({"Orchestr", sender})
      |> subject(subject)
      |> text_body(body)

    with {:ok, _metadata} <- Mailer.deliver(email) do
      {:ok, email}
    end
  end
end
