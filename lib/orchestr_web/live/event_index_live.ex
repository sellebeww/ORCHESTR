# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.EventIndexLive do
  use OrchestrWeb, :live_view

  import OrchestrWeb.EventComponents

  alias Orchestr.Events

  @impl true
  def mount(_params, _session, socket) do
    events = Events.list_events_for(socket.assigns.current_scope.user)
    {:ok, assign(socket, events: events, page_title: "Acara")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <section class="event-page">
        <header class="event-heading">
          <h1>Acara Anda</h1>
          <.link navigate={~p"/events/new"} class="btn btn-primary">Buat acara</.link>
        </header>

        <p :if={@events == []} class="event-panel">
          Belum ada acara. Buat acara untuk menyusun rundown.
        </p>

        <ul :if={@events != []} id="events" class="event-list">
          <li :for={event <- @events} id={"event-#{event.id}"} class="event-panel">
            <.link navigate={~p"/events/#{event.id}"} class="event-list-link">
              <h2>{event.name}</h2>
              <span class="event-status">{status_label(event.status)}</span>
            </.link>
            <p>
              <time datetime={DateTime.to_iso8601(event.starts_at)}>
                {local_time(event.starts_at, event.timezone)}
              </time>
              <span>{event.timezone}</span>
            </p>
            <p :if={event.venue}>{event.venue}</p>
          </li>
        </ul>
      </section>
    </Layouts.app>
    """
  end
end
