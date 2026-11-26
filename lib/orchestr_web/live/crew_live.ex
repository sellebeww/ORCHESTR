# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.CrewLive do
  use OrchestrWeb, :live_view

  import OrchestrWeb.EventComponents

  alias Orchestr.Events
  alias OrchestrWeb.{CrewSession, EventPresence, EventSync}

  @impl true
  def mount(%{"id" => id}, session, socket) do
    with {:ok, grant} <- CrewSession.grant(session, id),
         {:ok, view} <- Events.view(grant.event_id, grant) do
      enter(socket, grant, view, session)
    else
      _ -> {:ok, unavailable(socket)}
    end
  end

  defp enter(socket, grant, _view, %{"crew_name" => name, "crew_browser_id" => browser_id}) do
    socket =
      socket
      |> assign(grant: grant)
      |> EventSync.subscribe(grant.event_id)

    if connected?(socket),
      do: Phoenix.PubSub.subscribe(Orchestr.PubSub, Events.crew_topic(grant.link_id))

    case Events.view(grant.event_id, grant) do
      {:ok, view} ->
        socket = EventPresence.crew(socket, grant.event_id, browser_id, name, view.view_role)
        if connected?(socket), do: schedule_expiry(view)
        {:ok, assign_view(socket, view)}

      {:error, _reason} ->
        {:ok, unavailable(socket)}
    end
  end

  defp enter(socket, grant, _view, _session),
    do: {:ok, redirect(socket, to: ~p"/c/name/#{grant.link_id}")}

  @impl true
  def handle_info(:revoked, socket), do: {:noreply, unavailable(socket)}

  def handle_info(:crew_expiry, socket) do
    socket = refresh(socket)
    if socket.assigns.view, do: schedule_expiry(socket.assigns.view)
    {:noreply, socket}
  end

  def handle_info(
        {:event_changed, %{event_id: id}},
        %{assigns: %{grant: %{event_id: id}}} = socket
      ),
      do: {:noreply, refresh(socket)}

  def handle_info(:event_resync, socket) do
    EventSync.schedule_next()
    {:noreply, refresh(socket)}
  end

  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket),
    do: {:noreply, EventPresence.refresh(socket)}

  @impl true
  def handle_event(_event, _params, socket),
    do: {:noreply, put_flash(socket, :error, "Tampilan kru hanya untuk dibaca.")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} crew>
      <section id="crew-page" class="event-page crew-page">
        <header class="event-heading">
          <div>
            <h1>{@view.event.name}</h1>
            <p>Tampilan kru · {role_label(@view.view_role)}</p>
          </div>
          <span class="event-status">{status_label(@view.event.status)}</span>
        </header>
        <.connection_status page_id="crew-page" view={@view} />
        <.rundown_documents
          print={~p"/c/view/#{@grant.link_id}/print"}
          snapshot={~p"/c/view/#{@grant.link_id}/snapshot.html"}
        />
        <div class="run-cards">
          <section class="event-panel run-current">
            <h2>Sedang berjalan</h2>
            <p :if={!@view.running}>Belum ada mata acara yang berjalan.</p>
            <div :if={@view.running}>
              <h3>{@view.running.title}</h3>
              <div
                id={"crew-countdown-#{@view.running.id}"}
                class="run-timer"
                phx-hook="Countdown"
                data-target-ms={DateTime.to_unix(@view.running.target_at, :millisecond)}
                data-server-now-ms={DateTime.to_unix(@view.server_now, :millisecond)}
              >
                <span data-countdown-status aria-live="polite">Sisa waktu</span>
                <strong data-countdown-text aria-live="off">
                  {duration(abs(DateTime.diff(@view.running.target_at, @view.server_now)))}
                </strong>
              </div>
              <p class="countdown-stale">Hitung mundur mungkin tidak terbaru.</p>
            </div>
          </section>
          <section class="event-panel run-next">
            <h2>Berikutnya</h2>
            <p :if={!@view.next}>Tidak ada mata acara berikutnya untuk peran ini.</p>
            <div :if={@view.next}>
              <h3>{@view.next.title}</h3>
              <p>{local_time(@view.next.projected_start, @view.event.timezone, "%H:%M:%S")}</p>
              <p :if={@view.next.person_in_charge}>{@view.next.person_in_charge}</p>
            </div>
          </section>
        </div>
        <section class="space-y-3">
          <h2>Rundown</h2>
          <p :if={@view.items == []}>Belum ada mata acara untuk peran ini.</p>
          <ol id="crew-items" class="event-list">
            <li :for={item <- @view.items} id={"crew-item-#{item.id}"} class="event-panel space-y-2">
              <h3>{item.title}</h3>
              <p>
                <time datetime={DateTime.to_iso8601(item.projected_start)}>
                  {local_time(item.projected_start, @view.event.timezone, "%H:%M:%S")}
                </time>
                –
                <time datetime={DateTime.to_iso8601(item.projected_end)}>
                  {local_time(item.projected_end, @view.event.timezone, "%H:%M:%S")}
                </time>
              </p>
              <p>{status_label(item.status)} · {crew_delay(item.delay_seconds)}</p>
              <p :if={item.person_in_charge}>{item.person_in_charge}</p>
              <p :if={item.notes}>{item.notes}</p>
              <p :for={{role, note} <- Enum.sort(item.role_notes)}>
                <strong>{role_label(role)}</strong> · {note}
              </p>
            </li>
          </ol>
        </section>
        <.online_list online={@online} />
      </section>
    </Layouts.app>
    """
  end

  defp refresh(socket) do
    grant = socket.assigns.grant

    case Events.view(grant.event_id, grant) do
      {:ok, view} -> assign_view(socket, view)
      {:error, _reason} -> unavailable(socket)
    end
  end

  defp assign_view(socket, view), do: assign(socket, view: view, page_title: "Rundown kru")

  defp unavailable(socket) do
    socket
    |> EventPresence.leave()
    |> assign(view: nil)
    |> redirect(to: ~p"/tautan-tidak-tersedia")
  end

  defp schedule_expiry(view) do
    remaining_ms = DateTime.diff(view.expires_at, view.server_now, :millisecond)
    Process.send_after(self(), :crew_expiry, max(1, remaining_ms + 1))
  end

  defp crew_delay(seconds) when seconds > 0, do: "Mundur #{duration(seconds)}"
  defp crew_delay(seconds) when seconds < 0, do: "Lebih cepat #{duration(abs(seconds))}"
  defp crew_delay(_seconds), do: "Sesuai rencana"
end
