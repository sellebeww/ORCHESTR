# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.RundownLive do
  use OrchestrWeb, :live_view

  import OrchestrWeb.EventComponents

  alias Orchestr.Events
  alias Orchestr.Events.{Policy, RundownItem, Schedule}
  alias OrchestrWeb.{EventPresence, EventSync}

  @role_options [
    panggung: "Panggung",
    talent: "Kedatangan talent",
    konsumsi: "Konsumsi",
    dokumentasi: "Dokumentasi"
  ]

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    case Events.view(id, socket.assigns.current_scope.user) do
      {:ok, view} ->
        socket = EventSync.subscribe(socket, view.event.id)
        {:ok, load_event(socket, view.event.id)}

      {:error, _reason} ->
        {:ok, unavailable(socket)}
    end
  end

  @impl true
  def handle_info({:event_changed, %{event_id: id, rev: rev}}, socket) do
    event = socket.assigns.event
    {:noreply, if(id == event.id and rev > event.rev, do: load_event(socket, id), else: socket)}
  end

  def handle_info(:event_resync, socket) do
    EventSync.schedule_next()
    {:noreply, load_event(socket, socket.assigns.event.id)}
  end

  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket),
    do: {:noreply, EventPresence.refresh(socket)}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <section class="event-page">
        <div class="rundown-actions">
          <.link navigate={~p"/events"}>Kembali ke acara</.link>
          <.link navigate={~p"/events/#{@event.id}/run"}>Panel kendali</.link>
          <.link navigate={~p"/events/#{@event.id}/report"}>Laporan waktu aktual</.link>
          <.link
            :if={allowed?(@actor, :manage_members, @event)}
            navigate={~p"/events/#{@event.id}/settings"}
          >Pengaturan acara</.link>
        </div>
        <header class="event-heading">
          <div>
            <h1>{@event.name}</h1>
            <p>
              <time datetime={DateTime.to_iso8601(@event.starts_at)}>
                {local_time(@event.starts_at, @event.timezone)}
              </time>
              <span>{@event.timezone}</span>
            </p>
            <p :if={@event.venue}>{@event.venue}</p>
          </div>
          <span class="event-status">{status_label(@event.status)}</span>
        </header>

        <section class="event-panel rundown-summary" aria-label="Ringkasan rencana">
          <p>
            <strong>Total durasi rencana</strong> {duration(
              DateTime.diff(@planned_end, @event.starts_at)
            )}
          </p>
          <p><strong>Selesai menurut rencana</strong> {local_time(@planned_end, @event.timezone)}</p>
        </section>

        <section
          :if={@event.status != :finished and allowed?(@actor, :add_item, @event)}
          class="event-panel space-y-3"
          aria-labelledby="add-item-title"
        >
          <h2 id="add-item-title">Tambah mata acara</h2>
          <.form for={@add_form} id="add-item-form" phx-submit="add_item" class="rundown-form">
            <input type="hidden" name="expected_rev" value={@event.rev} />
            <.input field={@add_form[:title]} label="Judul" maxlength="120" required />
            <.duration_fields form={@add_form} />
            <.button class="btn btn-primary" phx-disable-with="Menambahkan…">Tambah</.button>
          </.form>
        </section>

        <section aria-labelledby="rundown-title" class="space-y-3">
          <h2 id="rundown-title">Rundown</h2>
          <p :if={@entries == []}>Belum ada mata acara.</p>
          <ol id="rundown-items" class="event-list">
            <li :for={{item, row} <- @entries} id={"item-#{item.id}"} class="event-panel rundown-item">
              <div class="rundown-item-details">
                <h3>{item.position}. {item.title}</h3>
                <p class="rundown-item-time">
                  <time datetime={DateTime.to_iso8601(row.planned_start)}>
                    {local_time(row.planned_start, @event.timezone, "%H:%M:%S")}
                  </time>
                  <span aria-hidden="true">–</span>
                  <time datetime={DateTime.to_iso8601(row.planned_end)}>
                    {local_time(row.planned_end, @event.timezone, "%H:%M:%S")}
                  </time>
                  <span>· {duration(item.planned_duration_seconds)}</span>
                </p>
                <p :if={item.person_in_charge}>{item.person_in_charge}</p>
                <p :if={item.status != :pending} class="event-status">{status_label(item.status)}</p>
              </div>

              <div :if={editable?(@event, item, @actor)} class="rundown-actions">
                <button type="button" class="btn" phx-click="edit_item" phx-value-id={item.id}>Edit</button>
                <button
                  :if={item.status == :pending and allowed?(@actor, :reorder, @event)}
                  disabled={item.position == @first_pending}
                  type="button"
                  class="btn"
                  phx-click="move_item"
                  phx-value-id={item.id}
                  phx-value-direction="up"
                  phx-value-rev={@event.rev}
                  aria-label={"Naikkan #{item.title}"}
                >
                  Naik
                </button>
                <button
                  :if={item.status == :pending and allowed?(@actor, :reorder, @event)}
                  disabled={item.position == length(@entries)}
                  type="button"
                  class="btn"
                  phx-click="move_item"
                  phx-value-id={item.id}
                  phx-value-direction="down"
                  phx-value-rev={@event.rev}
                  aria-label={"Turunkan #{item.title}"}
                >
                  Turun
                </button>
                <button
                  :if={item.status == :pending and allowed?(@actor, :delete_item, @event)}
                  type="button"
                  class="btn rundown-delete"
                  phx-click="delete_item"
                  phx-value-id={item.id}
                  phx-value-rev={@event.rev}
                  data-confirm={"Hapus “#{item.title}” dari rundown?"}
                >
                  Hapus
                </button>
              </div>

              <.edit_form
                :if={@editing_id == item.id}
                form={@edit_form}
                item={item}
                rev={@editing_rev}
                roles={@role_options}
              />
            </li>
          </ol>
        </section>
        <.online_list online={@online} />
      </section>
    </Layouts.app>
    """
  end

  attr :form, Phoenix.HTML.Form, required: true
  attr :item, RundownItem, required: true
  attr :rev, :integer, required: true
  attr :roles, :list, required: true

  defp edit_form(assigns) do
    ~H"""
    <.form for={@form} id="edit-item-form" phx-submit="save_item" class="rundown-edit space-y-3">
      <h3>Edit {@item.title}</h3>
      <input type="hidden" name="expected_rev" value={@rev} />

      <.input
        :if={@item.status == :pending}
        field={@form[:title]}
        label="Judul"
        maxlength="120"
        required
      />
      <.duration_fields form={@form} />

      <div :if={@item.status == :pending} class="space-y-3">
        <.input field={@form[:person_in_charge]} label="Penanggung jawab" maxlength="80" />
        <.input field={@form[:notes]} type="textarea" label="Catatan umum" maxlength="1000" />
        <fieldset class="rundown-audiences">
          <legend>Audiens</legend>
          <p>Biarkan kosong agar terlihat oleh semua peran.</p>
          <input type="hidden" name="item[audiences][]" value="" />
          <label :for={{role, label} <- @roles}>
            <input
              type="checkbox"
              class="checkbox"
              name="item[audiences][]"
              value={role}
              checked={selected?(@form[:audiences].value, role)}
            />
            {label}
          </label>
          <.error :for={error <- @form[:audiences].errors}>{translate_error(error)}</.error>
        </fieldset>
        <.input
          :for={{role, label} <- @roles}
          type="textarea"
          id={"role-note-#{role}"}
          name={"item[role_notes][#{role}]"}
          value={role_note(@form[:role_notes].value, role)}
          label={"Catatan #{label}"}
          maxlength="500"
        />
        <.error :for={error <- @form[:role_notes].errors}>{translate_error(error)}</.error>
      </div>

      <div class="rundown-actions">
        <.button class="btn btn-primary" phx-disable-with="Menyimpan…">Simpan perubahan</.button>
        <button type="button" class="btn" phx-click="cancel_edit">Batal</button>
      </div>
    </.form>
    """
  end

  @impl true
  def handle_event("add_item", %{"item" => attrs, "expected_rev" => rev}, socket) do
    run_form(socket, {:add_item, attrs}, rev, :add_form)
  end

  def handle_event("edit_item", %{"id" => id}, socket) do
    event = socket.assigns.event

    case Enum.find(event.items, &(&1.id == id and editable?(event, &1, socket.assigns.actor))) do
      nil ->
        {:noreply, put_flash(socket, :error, "Mata acara tidak dapat diedit.")}

      item ->
        {:noreply,
         assign(socket,
           editing_id: id,
           editing_rev: event.rev,
           edit_form: item_form(item, :edit_form)
         )}
    end
  end

  def handle_event("cancel_edit", _params, socket) do
    {:noreply, close_editor(socket)}
  end

  def handle_event("save_item", %{"item" => attrs, "expected_rev" => rev}, socket) do
    case socket.assigns.editing_id do
      nil -> {:noreply, put_flash(socket, :error, "Pilih mata acara yang akan diedit.")}
      id -> run_form(socket, {:update_item, id, normalize_audiences(attrs)}, rev, :edit_form)
    end
  end

  def handle_event("delete_item", %{"id" => id, "rev" => rev}, socket) do
    run_form(socket, {:delete_item, id}, rev, nil)
  end

  def handle_event("move_item", %{"id" => id, "direction" => direction, "rev" => rev}, socket) do
    ids = Enum.map(socket.assigns.event.items, & &1.id)

    case move(ids, id, direction) do
      {:ok, reordered} -> run_form(socket, {:reorder, reordered}, rev, nil)
      :error -> {:noreply, put_flash(socket, :error, "Urutan itu tidak dapat dipakai.")}
    end
  end

  defp load_event(socket, id) do
    case Events.view(id, socket.assigns.current_scope.user) do
      {:ok, view} ->
        if socket.assigns[:event] && socket.assigns.event.rev == view.rev do
          socket
        else
          assign_snapshot(socket, view)
        end

      {:error, :unavailable} when is_map_key(socket.assigns, :event) ->
        socket

      {:error, _reason} ->
        unavailable(socket)
    end
  end

  defp assign_snapshot(socket, view) do
    event = %{view.event | items: view.items}

    first_pending =
      Enum.find_value(view.items, fn item -> if item.status == :pending, do: item.position end)

    socket =
      if Enum.any?(
           view.items,
           &(&1.id == socket.assigns[:editing_id] and editable?(event, &1, view.actor))
         ) do
        socket
      else
        close_editor(socket)
      end

    socket
    |> EventPresence.member(event.id, socket.assigns.current_scope.user, view.actor.kind)
    |> assign(
      event: event,
      actor: view.actor,
      entries: Enum.zip(view.items, view.schedule),
      first_pending: first_pending,
      planned_end: Schedule.planned_end(event, view.schedule),
      page_title: event.name,
      role_options: @role_options,
      add_form: item_form(%RundownItem{planned_duration_seconds: 60}, :add_form)
    )
  end

  defp close_editor(socket), do: assign(socket, editing_id: nil, editing_rev: nil, edit_form: nil)

  defp unavailable(socket) do
    socket
    |> EventPresence.leave()
    |> put_flash(:error, "Acara tidak ditemukan.")
    |> redirect(to: ~p"/events")
  end

  defp item_form(item, form_key) do
    total = item.planned_duration_seconds
    item = %{item | duration_minutes: div(total, 60), duration_seconds: rem(total, 60)}
    to_form(RundownItem.changeset(item, %{}), as: :item, id: Atom.to_string(form_key))
  end

  defp editable?(event, item, actor) do
    event.status != :finished and item.status in [:pending, :running] and
      allowed?(
        actor,
        {:update_item, item, %{planned_duration_seconds: item.planned_duration_seconds}},
        event
      )
  end

  defp allowed?(actor, command, event), do: Policy.can?(actor, command, event)

  defp run_form(socket, command, rev, form_key) do
    %{event: event, current_scope: scope} = socket.assigns

    case Events.run(event.id, scope.user, command, expected_rev: parse_rev(rev)) do
      {:ok, _rev} ->
        {:noreply,
         socket
         |> close_editor()
         |> load_event(event.id)
         |> put_flash(:info, "Rundown diperbarui.")}

      {:error, :stale} ->
        {:noreply,
         socket
         |> close_editor()
         |> load_event(event.id)
         |> put_flash(:error, "Rundown sudah berubah. Tinjau versi terbaru lalu coba lagi.")}

      {:error, %Ecto.Changeset{} = changeset} when not is_nil(form_key) ->
        {:noreply,
         assign(socket, form_key, to_form(changeset, as: :item, id: Atom.to_string(form_key)))}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Perubahan ini tidak dapat disimpan.")}
    end
  rescue
    Ecto.NoResultsError ->
      {:noreply,
       socket
       |> EventPresence.leave()
       |> put_flash(:error, "Acara tidak ditemukan.")
       |> redirect(to: ~p"/events")}
  end

  defp parse_rev(rev) when is_binary(rev) do
    case Integer.parse(rev) do
      {number, ""} when number >= 0 -> number
      _ -> :invalid
    end
  end

  defp parse_rev(_rev), do: :invalid

  defp move(ids, id, direction) when direction in ["up", "down"] do
    delta = if direction == "up", do: -1, else: 1

    with index when is_integer(index) <- Enum.find_index(ids, &(&1 === id)),
         target when target >= 0 and target < length(ids) <- index + delta do
      neighbor = Enum.at(ids, target)
      {:ok, ids |> List.replace_at(index, neighbor) |> List.replace_at(target, id)}
    else
      _ -> :error
    end
  end

  defp move(_ids, _id, _direction), do: :error

  defp selected?(values, role),
    do: role in List.wrap(values) or Atom.to_string(role) in List.wrap(values)

  defp role_note(notes, role) when is_map(notes), do: Map.get(notes, Atom.to_string(role))
  defp role_note(_notes, _role), do: nil

  defp normalize_audiences(%{"audiences" => roles} = attrs) when is_list(roles),
    do: Map.put(attrs, "audiences", Enum.reject(roles, &(&1 == "")))

  defp normalize_audiences(attrs), do: attrs
end
