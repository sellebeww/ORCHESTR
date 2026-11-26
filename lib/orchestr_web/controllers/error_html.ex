# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.ErrorHTML do
  @moduledoc "Renders standalone error pages."
  use OrchestrWeb, :html

  def render("404.html", _assigns) do
    error_page("Halaman tidak ditemukan", "Periksa alamat atau kembali ke beranda.")
  end

  def render("500.html", _assigns) do
    error_page("Terjadi kesalahan", "Coba lagi dalam beberapa saat.")
  end

  def render(_template, _assigns) do
    error_page("Permintaan tidak dapat diproses", "Periksa permintaan dan coba lagi.")
  end

  defp error_page(title, message) do
    assigns = %{title: title, message: message}

    ~H"""
    <!DOCTYPE html>
    <html lang="id">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="author" content="Vassel Goleyu" />
        <title>{@title} · Orchestr</title>
        <link rel="stylesheet" href={~p"/assets/css/app.css"} />
      </head>
      <body>
        <main class="site-main">
          <section class="account-card">
            <h1>{@title}</h1>
            <p class="my-4">{@message}</p>
            <a class="btn btn-primary" href={~p"/"}>Ke beranda</a>
          </section>
        </main>
        <footer class="site-footer">© 2026 Vassel Goleyu</footer>
      </body>
    </html>
    """
  end
end
