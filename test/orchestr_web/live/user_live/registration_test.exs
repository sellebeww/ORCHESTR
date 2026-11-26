# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.UserLive.RegistrationTest do
  use OrchestrWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Orchestr.AccountsFixtures

  describe "Registration page" do
    test "renders registration page", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/users/register")

      assert html =~ "Daftar"
      assert html =~ "Masuk"
    end

    test "redirects if already logged in", %{conn: conn} do
      result =
        conn
        |> log_in_user(user_fixture())
        |> live(~p"/users/register")
        |> follow_redirect(conn, ~p"/")

      assert {:ok, _conn} = result
    end

    test "renders errors for invalid data", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/register")

      result =
        lv
        |> element("#registration_form")
        |> render_change(user: %{"email" => "with spaces"})

      assert result =~ "Daftar"
      assert result =~ "harus memakai tanda @ tanpa spasi"
    end
  end

  describe "register user" do
    test "creates account but does not log in", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/register")

      email = unique_user_email()
      form = form(lv, "#registration_form", user: valid_user_attributes(email: email))

      {:ok, _lv, html} =
        render_submit(form)
        |> follow_redirect(conn, ~p"/users/log-in")

      assert html =~ "Periksa email Anda untuk melanjutkan."
      assert Orchestr.Accounts.get_user_by_email(email).display_name == "Nadia"
    end

    test "returns the same confirmation for an existing email without changing the account", %{
      conn: conn
    } do
      {:ok, lv, _html} = live(conn, ~p"/users/register")

      user = user_fixture(%{email: "test@email.com"})

      {:ok, _lv, html} =
        lv
        |> form("#registration_form",
          user: %{"email" => user.email, "display_name" => "Nadia"}
        )
        |> render_submit()
        |> follow_redirect(conn, ~p"/users/log-in")

      assert html =~ "Periksa email Anda untuk melanjutkan."
      assert Orchestr.Accounts.get_user_by_email(user.email).id == user.id
    end
  end

  describe "registration navigation" do
    test "redirects to login page when the Log in button is clicked", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/register")

      {:ok, _login_live, login_html} =
        lv
        |> element("main a", "Masuk")
        |> render_click()
        |> follow_redirect(conn, ~p"/users/log-in")

      assert login_html =~ "Masuk"
    end
  end
end
