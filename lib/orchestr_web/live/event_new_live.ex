# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.EventNewLive do
  use OrchestrWeb, :live_view

  alias Orchestr.Events
  alias Orchestr.Events.Event

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "Buat acara", form: to_form(Events.change_event(%Event{})))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <section class="account-card space-y-4">
        <.link navigate={~p"/events"}>Kembali ke acara</.link>
        <h1>Buat acara</h1>

        <.form for={@form} id="event-form" phx-change="validate" phx-submit="save" class="space-y-3">
          <.input field={@form[:name]} label="Nama acara" maxlength="120" required />
          <.input
            field={@form[:local_start]}
            type="datetime-local"
            label="Tanggal dan jam mulai"
            step="1"
            required
          />
          <.input
            field={@form[:timezone]}
            label="Zona waktu"
            list="event-timezones"
            spellcheck="false"
            required
          />
          <datalist id="event-timezones">
            <option value="Asia/Jakarta" />
            <option value="Asia/Makassar" />
            <option value="Asia/Jayapura" />
          </datalist>
          <.input field={@form[:venue]} label="Lokasi (opsional)" maxlength="120" />
          <.button class="btn btn-primary" phx-disable-with="Menyimpan…">Buat acara</.button>
        </.form>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def handle_event("validate", %{"event" => attrs}, socket) do
    {:noreply,
     assign(socket, :form, to_form(Events.change_event(%Event{}, attrs), action: :validate))}
  end

  def handle_event("save", %{"event" => attrs}, socket) do
    case Events.create_event(socket.assigns.current_scope.user, attrs) do
      {:ok, event} ->
        {:noreply,
         socket |> put_flash(:info, "Acara dibuat.") |> push_navigate(to: ~p"/events/#{event.id}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}

      {:error, :forbidden} ->
        {:noreply, redirect(socket, to: ~p"/users/log-in")}
    end
  end
end
