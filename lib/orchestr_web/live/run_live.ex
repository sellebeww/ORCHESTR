# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.RunLive do
  use OrchestrWeb, :live_view

  import OrchestrWeb.EventComponents

  alias Orchestr.{Duration, Events}
  alias Orchestr.Events.Policy
  alias OrchestrWeb.{EventPresence, EventSync}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    user = socket.assigns.current_scope.user

    case Events.view(id, user) do
      {:ok, view} ->
        socket = EventSync.subscribe(socket, view.event.id)
        {:ok, refresh(assign_snapshot(socket, view))}

      {:error, _reason} ->
        {:ok, unavailable(socket)}
    end
  end

  @impl true
  def handle_info({:event_changed, %{event_id: id, rev: rev}}, socket) do
    current = socket.assigns.view

    {:noreply,
     if(id == current.event.id and rev > current.rev, do: refresh(socket), else: socket)}
  end

  def handle_info(:event_resync, socket) do
    EventSync.schedule_next()
    {:noreply, refresh(socket)}
  end

  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket),
    do: {:noreply, EventPresence.refresh(socket)}

  @impl true
  def handle_event("command", params, socket) do
    case command(params) do
      {:ok, command, rev} ->
        run_command(socket, command, rev)

      :error ->
        {:noreply, put_flash(socket, :error, "Permintaan kendali tidak valid.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <section id="run-page" class="event-page run-page">
        <.link class="run-back" navigate={~p"/events/#{@view.event.id}"}>Kembali ke editor rundown</.link>
        <header class="event-heading">
          <div>
            <h1>{@view.event.name}</h1>
            <p>{local_time(@view.event.starts_at, @view.event.timezone)} · {@view.event.timezone}</p>
          </div>
          <span class="event-status" role="status">{status_label(@view.event.status)}</span>
        </header>

        <.connection_status page_id="run-page" view={@view} />
        <.rundown_documents
          print={~p"/events/#{@view.event.id}/print"}
          snapshot={~p"/events/#{@view.event.id}/snapshot.html"}
        />
        <.link class="run-back" navigate={~p"/events/#{@view.event.id}/report"}>
          Laporan waktu aktual
        </.link>

        <div class="run-actions">
          <.command_button
            :if={@view.event.status == :draft and permitted?(@actor, :start_event, @view)}
            action="start_event"
            rev={@view.rev}
            primary
            disabled={@view.items == []}
          >Mulai acara</.command_button>
          <p :if={@view.event.status == :draft and @view.items == []}>
            Tambahkan mata acara untuk mulai.
          </p>
          <.command_button
            :if={@view.event.status == :live and permitted?(@actor, :finish_event, @view)}
            action="finish_event"
            rev={@view.rev}
            confirmation="Akhiri acara? Mata acara yang tersisa akan dilewati."
          >Akhiri acara</.command_button>
          <div
            :if={not is_nil(@view.undo_until) and permitted?(@actor, :undo_last, @view)}
            id="undo-countdown"
            class="run-undo"
            phx-hook="Countdown"
            data-mode="undo"
            data-target-ms={DateTime.to_unix(@view.undo_until, :millisecond)}
            data-server-now-ms={DateTime.to_unix(@view.server_now, :millisecond)}
          >
            <.command_button action="undo_last" rev={@view.rev}>Urungkan</.command_button>
            <span data-countdown-text aria-live="off">{Duration.clock(
              remaining(@view.undo_until, @view.server_now)
            )}</span>
            <span class="sr-only" data-countdown-status aria-live="polite"></span>
            <span class="countdown-stale">Hitung mundur mungkin tidak terbaru.</span>
          </div>
        </div>

        <div :if={@view.event.status == :live} class="run-cards">
          <section class="event-panel run-current" aria-labelledby="running-title">
            <h2 id="running-title">Sedang berjalan</h2>
            <p :if={!@running}>Belum ada mata acara yang berjalan.</p>
            <div :if={@running}>
              <h3>{@running.title}</h3>
              <p :if={@running.person_in_charge}>{@running.person_in_charge}</p>
              <div
                id={"countdown-#{@running.id}"}
                class="run-timer"
                phx-hook="Countdown"
                data-target-ms={DateTime.to_unix(@running_target, :millisecond)}
                data-server-now-ms={DateTime.to_unix(@view.server_now, :millisecond)}
                data-overrun={to_string(DateTime.after?(@view.server_now, @running_target))}
              >
                <span data-countdown-status aria-live="polite">
                  {if DateTime.after?(@view.server_now, @running_target),
                    do: "Lewat durasi",
                    else: "Sisa waktu"}
                </span>
                <strong data-countdown-text aria-live="off">
                  {Duration.clock(remaining(@running_target, @view.server_now))}
                </strong>
              </div>
              <p class="countdown-stale">Hitung mundur mungkin tidak terbaru.</p>
              <.form
                :if={permitted?(@actor, :finish_item, @view)}
                for={%{}}
                id="finish-item-form"
                phx-submit="command"
                class="space-y-2"
              >
                <input type="hidden" name="action" value="finish_item" />
                <input type="hidden" name="item_id" value={@running.id} />
                <input type="hidden" name="rev" value={@view.rev} />
                <.input
                  name="note"
                  id="finish-item-note"
                  value={@running.run_note || ""}
                  label="Catatan (opsional)"
                  maxlength="300"
                />
                <.button class="btn btn-primary" phx-disable-with="Menyimpan…">Selesai</.button>
              </.form>
            </div>
          </section>

          <section class="event-panel run-next" aria-labelledby="next-title">
            <h2 id="next-title">Berikutnya</h2>
            <p :if={!@next}>Rundown telah dijalankan.</p>
            <div :if={@next}>
              <h3>{@next.title}</h3>
              <p :if={@next.person_in_charge}>{@next.person_in_charge}</p>
              <p>
                Proyeksi mulai {local_time(
                  @next_row.projected_start,
                  @view.event.timezone,
                  "%H:%M:%S"
                )}
              </p>
              <div class="run-actions">
                <.command_button
                  :if={permitted?(@actor, :start_item, @view)}
                  action="start_item"
                  id={@next.id}
                  rev={@view.rev}
                  primary
                >Mulai</.command_button>
                <.command_button
                  :if={permitted?(@actor, :skip_item, @view)}
                  action="skip_item"
                  id={@next.id}
                  rev={@view.rev}
                >Lewati</.command_button>
              </div>
            </div>
          </section>
        </div>

        <section aria-labelledby="run-list-title" class="space-y-3">
          <h2 id="run-list-title">Proyeksi rundown</h2>
          <p :if={@entries == []}>Belum ada mata acara.</p>
          <ol id="run-items" class="event-list">
            <li :for={{item, row} <- @entries} id={"run-item-#{item.id}"} class="event-panel run-row">
              <div>
                <h3>{item.position}. {item.title}</h3>
                <p>
                  <time datetime={DateTime.to_iso8601(row.projected_start)}>
                    {local_time(row.projected_start, @view.event.timezone, "%H:%M:%S")}
                  </time>
                  –
                  <time datetime={DateTime.to_iso8601(row.projected_end)}>
                    {local_time(row.projected_end, @view.event.timezone, "%H:%M:%S")}
                  </time>
                </p>
                <p :if={item.run_note} class="run-note">{item.run_note}</p>
              </div>
              <div class="run-row-meta">
                <span class="event-status">{status_label(item.status)}</span>
                <span class="run-delay" data-delay-seconds={row.delay_seconds}>
                  <span aria-hidden="true">{delay_icon(row.delay_seconds)}</span>
                  {delay_text(row.delay_seconds)}
                </span>
              </div>
            </li>
          </ol>
        </section>
        <.online_list online={@online} />
      </section>
    </Layouts.app>
    """
  end

  attr :action, :string, required: true
  attr :rev, :integer, required: true
  attr :id, :string, default: nil
  attr :confirmation, :string, default: nil
  attr :primary, :boolean, default: false
  attr :disabled, :boolean, default: false
  slot :inner_block, required: true

  defp command_button(assigns) do
    ~H"""
    <button
      type="button"
      class={["btn run-button", @primary && "btn-primary"]}
      phx-click="command"
      phx-value-action={@action}
      phx-value-id={@id}
      phx-value-rev={@rev}
      data-confirm={@confirmation}
      disabled={@disabled}
    >{render_slot(@inner_block)}</button>
    """
  end

  defp permitted?(actor, action, view), do: Policy.can?(actor, action, view.event)

  defp run_command(socket, command, rev) do
    %{actor: actor, view: view} = socket.assigns

    case Events.run(view.event.id, actor, command, expected_rev: rev) do
      {:ok, _rev} ->
        {:noreply, refresh(socket)}

      {:error, reason} ->
        {:noreply, socket |> refresh() |> put_flash(:error, error_message(reason))}
    end
  end

  defp refresh(socket) do
    case Events.view(socket.assigns.view.event.id, socket.assigns.actor) do
      {:ok, view} -> assign_snapshot(socket, view)
      {:error, :unavailable} -> socket
      {:error, _reason} -> unavailable(socket)
    end
  end

  defp assign_snapshot(socket, view) do
    entries = Enum.zip(view.items, view.schedule)
    running = Enum.find(view.items, &(&1.status == :running))
    {next, next_row} = Enum.find(entries, {nil, nil}, fn {item, _} -> item.status == :pending end)

    socket
    |> EventPresence.member(view.event.id, socket.assigns.current_scope.user, view.actor.kind)
    |> assign(
      view: view,
      actor: view.actor,
      entries: entries,
      running: running,
      running_target:
        running && DateTime.add(running.actual_started_at, running.planned_duration_seconds),
      next: next,
      next_row: next_row,
      page_title: "Panel kendali · #{view.event.name}"
    )
  end

  defp unavailable(socket) do
    socket
    |> EventPresence.leave()
    |> put_flash(:error, "Acara tidak ditemukan atau tidak dapat dibuka.")
    |> redirect(to: ~p"/events")
  end

  defp command(%{"action" => action, "rev" => rev} = params) when is_binary(rev) do
    with {rev, ""} when rev >= 0 <- Integer.parse(rev),
         {:ok, command} <- parse_action(action, params) do
      {:ok, command, rev}
    else
      _ -> :error
    end
  end

  defp command(_params), do: :error

  defp parse_action("start_event", _params), do: {:ok, :start_event}
  defp parse_action("finish_event", _params), do: {:ok, :finish_event}
  defp parse_action("undo_last", _params), do: {:ok, :undo_last}
  defp parse_action("start_item", %{"id" => id}), do: {:ok, {:start_item, id}}
  defp parse_action("skip_item", %{"id" => id}), do: {:ok, {:skip_item, id}}

  defp parse_action("finish_item", %{"item_id" => id, "note" => note}) when is_binary(note),
    do: {:ok, {:finish_item, id, if(String.trim(note) == "", do: nil, else: note)}}

  defp parse_action(_action, _params), do: :error

  defp error_message(:stale), do: "Rundown sudah berubah. Periksa versi terbaru."
  defp error_message(:undo_unavailable), do: "Aksi terakhir sudah tidak dapat diurungkan."
  defp error_message(:out_of_order), do: "Pilih mata acara berikutnya sesuai urutan."

  defp error_message(:unavailable),
    do: "Hasil aksi belum diketahui. Periksa keadaan acara sebelum mencoba lagi."

  defp error_message(%Ecto.Changeset{}), do: "Periksa catatan sebelum menyimpan."
  defp error_message(_reason), do: "Aksi ini tidak dapat dijalankan."

  defp remaining(target, now), do: abs(DateTime.diff(target, now))

  defp delay_text(seconds) when seconds > 0, do: "+#{Duration.clock(seconds)}"
  defp delay_text(seconds) when seconds < 0, do: "lebih cepat #{Duration.clock(abs(seconds))}"
  defp delay_text(_seconds), do: "Sesuai rencana"

  defp delay_icon(seconds) when seconds > 0, do: "↑"
  defp delay_icon(seconds) when seconds < 0, do: "↓"
  defp delay_icon(_seconds), do: "="
end
