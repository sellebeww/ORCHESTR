# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.EventComponents do
  @moduledoc "Shared formatting and controls for event pages."

  use OrchestrWeb, :html

  @doc "Returns the Indonesian label for an event or item status."
  def status_label(:draft), do: "Draf"
  def status_label(:live), do: "Berlangsung"
  def status_label(:finished), do: "Berakhir"
  def status_label(:pending), do: "Menunggu"
  def status_label(:running), do: "Berjalan"
  def status_label(:done), do: "Selesai"
  def status_label(:skipped), do: "Dilewati"

  @doc "Returns the readable Indonesian label for an event or crew role."
  def role_label(role) when role in [:owner, "owner"], do: "Pemilik"
  def role_label(role) when role in [:controller, "controller"], do: "Pemegang kendali"
  def role_label(role) when role in [:editor, "editor"], do: "Editor"
  def role_label(role) when role in [:panggung, "panggung"], do: "Panggung"
  def role_label(role) when role in [:talent, "talent"], do: "Kedatangan talent"
  def role_label(role) when role in [:konsumsi, "konsumsi"], do: "Konsumsi"
  def role_label(role) when role in [:dokumentasi, "dokumentasi"], do: "Dokumentasi"
  def role_label(role) when role in [:semua, "semua"], do: "Semua peran"

  @doc "Renders the list of people currently connected to the event."
  attr :online, :list, required: true

  def online_list(assigns) do
    ~H"""
    <section id="event-online" class="event-panel space-y-2">
      <h2>Daring · {length(@online)} orang</h2>
      <p :if={@online == []}>Belum ada yang terhubung.</p>
      <ul :if={@online != []} class="online-list">
        <li :for={person <- @online}>
          <strong>{person.name}</strong> <span>{role_label(person.role)}</span>
        </li>
      </ul>
    </section>
    """
  end

  @doc "Formats a UTC timestamp in the event's zone."
  def local_time(utc, zone, format \\ "%d-%m-%Y, %H:%M:%S") do
    utc |> DateTime.shift_zone!(zone) |> Calendar.strftime(format)
  end

  @doc "Formats a duration in minutes and seconds."
  def duration(total) do
    "#{div(total, 60)} mnt #{rem(total, 60)} dtk"
  end

  @doc "Shows when a disconnected LiveView last received an authorized snapshot."
  attr :page_id, :string, required: true
  attr :view, :map, required: true

  def connection_status(assigns) do
    sync_time = local_time(assigns.view.server_now, assigns.view.event.timezone, "%H:%M:%S")
    assigns = assign(assigns, :sync_time, sync_time)

    ~H"""
    <div
      id="connection-status"
      role="status"
      phx-hook="LastSync"
      phx-disconnected={JS.set_attribute({"data-outdated", ""}, to: "##{@page_id}")}
      phx-connected={JS.remove_attribute("data-outdated", to: "##{@page_id}")}
      data-sync-time={@sync_time}
      data-rev={@view.rev}
    >
      <p class="connection-banner">
        Terputus. Menampilkan data terakhir pukul <span data-last-sync>{@sync_time}</span>.
        Mencoba menyambung kembali.
      </p>
    </div>
    """
  end

  @doc "Links to the printable page and the downloadable offline file."
  attr :print, :string, required: true
  attr :snapshot, :string, required: true

  def rundown_documents(assigns) do
    ~H"""
    <nav class="run-actions" aria-label="Cadangan rundown">
      <.link href={@print} class="btn" target="_blank" rel="noopener">Cetak</.link>
      <.link href={@snapshot} class="btn" download>Unduh snapshot</.link>
    </nav>
    """
  end

  @doc "Renders the paired duration controls with their validation feedback."
  attr :form, Phoenix.HTML.Form, required: true

  def duration_fields(assigns) do
    ~H"""
    <fieldset class="rundown-duration">
      <legend>Durasi rencana</legend>
      <.input field={@form[:duration_minutes]} type="number" label="Menit" min="0" max="720" required />
      <.input field={@form[:duration_seconds]} type="number" label="Detik" min="0" max="59" required />
      <.error :for={error <- @form[:planned_duration_seconds].errors}>
        {translate_error(error)}
      </.error>
    </fieldset>
    """
  end
end
