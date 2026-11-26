# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.EventSettingsLive do
  use OrchestrWeb, :live_view

  import OrchestrWeb.EventComponents

  alias Orchestr.Crew.Link
  alias Orchestr.Events
  alias OrchestrWeb.EventSync

  @member_roles [:controller, :editor]

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    case Events.settings(id, socket.assigns.current_scope.user) do
      {:ok, data} ->
        socket =
          socket
          |> assign(
            issued: nil,
            roles: @member_roles,
            crew_roles: Link.roles(),
            settings: data,
            page_title: "Pengaturan acara"
          )
          |> EventSync.subscribe(data.id)
          |> refresh()

        {:ok, socket, temporary_assigns: [issued: nil]}

      {:error, _reason} ->
        {:ok, unavailable(socket)}
    end
  end

  @impl true
  def handle_info({:event_changed, %{event_id: id}}, %{assigns: %{settings: %{id: id}}} = socket),
    do: {:noreply, refresh(socket)}

  def handle_info(:event_resync, socket) do
    EventSync.schedule_next()
    {:noreply, refresh(socket)}
  end

  @impl true
  def handle_event("invite", %{"role" => role}, socket),
    do: issue(socket, {:create_invite, %{role: role}}, :invite)

  def handle_event("crew_link", %{"view_role" => role, "label" => label}, socket),
    do: issue(socket, {:create_crew_link, %{view_role: role, label: label}}, :crew)

  def handle_event("rotate_crew", %{"id" => id}, socket),
    do: issue(socket, {:rotate_crew_link, id}, :crew)

  def handle_event("revoke_invite", %{"id" => id}, socket),
    do: update(socket, {:revoke_invite, id})

  def handle_event("revoke_crew", %{"id" => id}, socket),
    do: update(socket, {:revoke_crew_link, id})

  def handle_event("change_member", %{"member_id" => id, "role" => role}, socket),
    do: update(socket, {:change_member, id, %{role: role}})

  def handle_event("remove_member", %{"id" => id}, socket),
    do: update(socket, {:remove_member, id})

  def handle_event("delete_event", %{"rev" => revision}, socket) when is_binary(revision) do
    %{settings: settings, current_scope: scope} = socket.assigns

    with {rev, ""} when rev >= 0 <- Integer.parse(revision),
         {:ok, :deleted} <- Events.run(settings.id, scope.user, :delete_event, expected_rev: rev) do
      {:noreply,
       socket |> put_flash(:info, "Draf acara dihapus.") |> push_navigate(to: ~p"/events")}
    else
      _ -> {:noreply, failure(socket)}
    end
  end

  def handle_event(_event, _params, socket),
    do: {:noreply, put_flash(socket, :error, "Permintaan pengaturan tidak valid.")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <section class="event-page">
        <.link navigate={~p"/events/#{@settings.id}"}>Kembali ke rundown</.link>
        <header class="event-heading">
          <div>
            <h1>Pengaturan acara</h1>
            <p>{@settings.name}</p>
          </div>
        </header>

        <section :if={@issued} id="issued-link" class="event-panel space-y-2">
          <h2>Tautan baru</h2>
          <p>Salin tautan ini sekarang. Tautan hanya ditampilkan saat dibuat.</p>
          <.input
            name="issued-link"
            id="issued-link-url"
            value={@issued}
            label="Alamat tautan"
            readonly
          />
          <button
            type="button"
            class="btn btn-primary"
            id="copy-issued-link"
            phx-hook="Copy"
            data-copy-input="issued-link-url"
          >Salin tautan</button>
          <span id="copy-issued-link-status" role="status"></span>
        </section>

        <section class="event-panel space-y-3" aria-labelledby="event-members-heading">
          <h2 id="event-members-heading">Anggota</h2>
          <p :if={@settings.members == []}>Belum ada editor atau pemegang kendali.</p>
          <ul id="event-members" class="event-list">
            <li :for={member <- @settings.members} id={"member-#{member.id}"} class="settings-row">
              <strong>{member.name}</strong>
              <.form
                for={%{}}
                id={"member-role-#{member.id}"}
                phx-submit="change_member"
                class="rundown-actions"
              >
                <input type="hidden" name="member_id" value={member.id} />
                <.input
                  type="select"
                  id={"role-#{member.id}"}
                  name="role"
                  label="Peran"
                  value={member.role}
                  options={role_options(@roles)}
                />
                <.button class="btn">Ubah peran</.button>
              </.form>
              <button
                type="button"
                class="btn rundown-delete"
                phx-click="remove_member"
                phx-value-id={member.id}
                data-confirm={"Keluarkan #{member.name} dari acara?"}
              >Keluarkan</button>
            </li>
          </ul>
        </section>

        <section class="event-panel space-y-3" aria-labelledby="event-invites-heading">
          <h2 id="event-invites-heading">Undangan anggota</h2>
          <.form for={%{}} id="invite-form" phx-submit="invite" class="rundown-actions">
            <.input
              type="select"
              id="invite-role"
              name="role"
              label="Peran undangan"
              value={:editor}
              options={role_options(@roles)}
            />
            <.button class="btn btn-primary">Buat undangan</.button>
          </.form>
          <ul id="event-invites" class="event-list">
            <li :for={invite <- @settings.invites} id={"invite-#{invite.id}"} class="settings-row">
              <div>
                <strong>{role_label(invite.role)}</strong>
                · {link_status(invite.status)}
                <p>{invite.uses_count}/{invite.max_uses} pemakaian</p>
              </div>
              <button
                :if={invite.status == :active}
                type="button"
                class="btn rundown-delete"
                phx-click="revoke_invite"
                phx-value-id={invite.id}
                data-confirm="Cabut undangan ini?"
              >Cabut</button>
            </li>
          </ul>
        </section>

        <section class="event-panel space-y-3" aria-labelledby="crew-links-heading">
          <h2 id="crew-links-heading">Tautan kru</h2>
          <.form for={%{}} id="crew-link-form" phx-submit="crew_link" class="settings-row">
            <.input
              type="select"
              id="crew-link-role"
              name="view_role"
              label="Peran kru"
              value={:panggung}
              options={role_options(@crew_roles)}
            />
            <.input id="crew-link-label" name="label" label="Label opsional" value="" maxlength="60" />
            <.button class="btn btn-primary">Buat tautan</.button>
          </.form>
          <ul id="crew-links" class="event-list">
            <li :for={link <- @settings.links} id={"crew-link-#{link.id}"} class="settings-row">
              <div>
                <strong>{link.label || role_label(link.view_role)}</strong>
                <p>{role_label(link.view_role)} · {link_status(link.status)}</p>
              </div>
              <div class="rundown-actions">
                <button
                  :if={link.status == :active}
                  type="button"
                  class="btn rundown-delete"
                  phx-click="revoke_crew"
                  phx-value-id={link.id}
                  data-confirm="Cabut tautan ini untuk semua perangkat?"
                >Cabut</button>
                <button
                  type="button"
                  class="btn"
                  phx-click="rotate_crew"
                  phx-value-id={link.id}
                  data-confirm="Buat tautan baru dan cabut tautan ini?"
                >Buat ulang</button>
              </div>
            </li>
          </ul>
        </section>
        <section :if={@settings.status == :draft} class="event-panel space-y-3">
          <h2>Hapus draf acara</h2>
          <button
            id="delete-event"
            type="button"
            class="btn rundown-delete"
            phx-click="delete_event"
            phx-value-rev={@settings.rev}
            data-confirm="Hapus draf acara beserta rundown, anggota, dan tautannya?"
          >Hapus draf</button>
        </section>
      </section>
    </Layouts.app>
    """
  end

  defp issue(socket, command, kind) do
    case submit(socket, command) do
      {:ok, token} when is_binary(token) ->
        link = if kind == :crew, do: url(~p"/c/#{token}"), else: url(~p"/join/#{token}")
        {:noreply, socket |> refresh() |> assign(issued: link)}

      {:error, _reason} ->
        {:noreply, failure(socket)}
    end
  end

  defp update(socket, command) do
    case submit(socket, command) do
      {:ok, _rev} -> {:noreply, socket |> refresh() |> put_flash(:info, "Pengaturan disimpan.")}
      {:error, _reason} -> {:noreply, failure(socket)}
    end
  end

  defp submit(socket, command),
    do: Events.run(socket.assigns.settings.id, socket.assigns.current_scope.user, command)

  defp refresh(socket) do
    case Events.settings(socket.assigns.settings.id, socket.assigns.current_scope.user) do
      {:ok, data} -> assign(socket, settings: data)
      {:error, _reason} -> unavailable(socket)
    end
  end

  defp unavailable(socket),
    do: socket |> put_flash(:error, "Acara tidak ditemukan.") |> redirect(to: ~p"/events")

  defp failure(socket),
    do: socket |> refresh() |> put_flash(:error, "Perubahan tidak dapat disimpan.")

  defp role_options(roles), do: Enum.map(roles, &{role_label(&1), &1})
  defp link_status(:active), do: "Aktif"
  defp link_status(:revoked), do: "Tercabut"
  defp link_status(:expired), do: "Kedaluwarsa"
  defp link_status(:used), do: "Habis"
end
