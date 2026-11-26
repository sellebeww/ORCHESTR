# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.ReportLive do
  use OrchestrWeb, :live_view

  import OrchestrWeb.EventComponents, only: [local_time: 2, status_label: 1]

  alias Orchestr.{Duration, Events, Reports}
  alias Orchestr.Events.Policy
  alias OrchestrWeb.EventSync

  embed_templates "report_live/*"

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    case Reports.fetch(id, socket.assigns.current_scope.user) do
      {:ok, report} ->
        socket =
          socket
          |> assign(report: report, note_draft: nil, page_title: "Laporan waktu aktual")
          |> EventSync.subscribe(report.event.id)

        {:ok, if(connected?(socket), do: refresh(socket), else: socket)}

      {:error, _reason} ->
        {:ok, unavailable(socket)}
    end
  end

  @impl true
  def render(assigns), do: report(assigns)

  @impl true
  def handle_info({:event_changed, %{event_id: id, rev: rev}}, socket) do
    event = socket.assigns.report.event
    {:noreply, if(id == event.id and rev > event.rev, do: refresh(socket), else: socket)}
  end

  def handle_info(:event_resync, socket) do
    EventSync.schedule_next()
    {:noreply, refresh(socket)}
  end

  @impl true
  def handle_event(event, %{"evaluation" => %{"notes" => notes, "rev" => rev}}, socket)
      when event in ["edit_notes", "save_notes"] and is_binary(notes) and is_binary(rev) do
    report = socket.assigns.report

    with true <- can_edit?(report),
         {revision, ""} when revision >= 0 <- Integer.parse(rev) do
      edit_or_save(socket, event, notes, revision)
    else
      _ -> {:noreply, put_flash(socket, :error, "Catatan evaluasi tidak dapat diubah.")}
    end
  end

  def handle_event(_event, _params, socket),
    do: {:noreply, put_flash(socket, :error, "Permintaan laporan tidak valid.")}

  defp edit_or_save(socket, "edit_notes", notes, rev),
    do: {:noreply, assign(socket, :note_draft, %{text: notes, rev: rev})}

  defp edit_or_save(socket, "save_notes", notes, rev) do
    %{event: event, actor: actor} = socket.assigns.report

    case Events.run(event.id, actor, {:set_evaluation_notes, notes}, expected_rev: rev) do
      {:ok, _rev} ->
        {:noreply,
         socket
         |> assign(:note_draft, nil)
         |> refresh()
         |> put_flash(:info, "Catatan evaluasi tersimpan.")}

      {:error, :stale} ->
        {:noreply,
         socket
         |> assign(:note_draft, %{text: notes, rev: nil})
         |> refresh()
         |> put_flash(
           :error,
           "Laporan sudah berubah. Tinjau catatan tersimpan sebelum menyimpan lagi."
         )}

      {:error, %Ecto.Changeset{}} ->
        {:noreply,
         socket
         |> assign(:note_draft, %{text: notes, rev: rev})
         |> put_flash(:error, "Catatan evaluasi maksimal 4.000 karakter.")}

      {:error, _reason} ->
        {:noreply,
         socket |> refresh() |> put_flash(:error, "Catatan evaluasi tidak dapat disimpan.")}
    end
  end

  defp refresh(socket) do
    case Reports.fetch(socket.assigns.report.event.id, socket.assigns.current_scope.user) do
      {:ok, report} -> assign(socket, :report, report)
      {:error, :unavailable} -> socket
      {:error, _reason} -> unavailable(socket)
    end
  end

  defp unavailable(socket) do
    socket
    |> put_flash(:error, "Acara tidak ditemukan atau tidak dapat dibuka.")
    |> redirect(to: ~p"/events")
  end

  defp can_edit?(report), do: Policy.can?(report.actor, :set_evaluation_notes, report.event)

  defp note_form(nil, event),
    do: note_form(%{text: event.evaluation_notes || "", rev: event.rev}, event)

  defp note_form(draft, event),
    do: to_form(%{"notes" => draft.text, "rev" => draft.rev || event.rev}, as: :evaluation)

  defp span_time(nil, _zone), do: "—"
  defp span_time(time, zone), do: local_time(time, zone)

  defp span_duration(nil), do: "—"
  defp span_duration(seconds), do: Duration.clock(seconds)

  defp percent(nil), do: "—"
  defp percent(value), do: String.replace(Float.to_string(value), ".", ",") <> "%"

  attr :seconds, :integer, default: nil

  defp delta(assigns) do
    ~H"""
    <span class="report-delta">
      <span :if={@seconds != nil} aria-hidden="true">{delta_icon(@seconds)}</span>
      {delta_label(@seconds)}
    </span>
    """
  end

  defp delta_icon(seconds) when seconds > 0, do: "↑"
  defp delta_icon(seconds) when seconds < 0, do: "↓"
  defp delta_icon(0), do: "="

  defp delta_label(nil), do: "—"
  defp delta_label(seconds) when seconds > 0, do: "+" <> Duration.clock(seconds)
  defp delta_label(seconds) when seconds < 0, do: "lebih cepat " <> Duration.clock(-seconds)
  defp delta_label(0), do: "00:00"

  attr :items, :list, required: true

  defp start_chart(assigns) do
    items = Enum.reject(assigns.items, &is_nil(&1.start_delta_seconds))
    extent = Enum.reduce(items, 1, &max(abs(&1.start_delta_seconds), &2))
    assigns = assign(assigns, plotted: items, extent: extent)

    ~H"""
    <section class="event-panel report-chart" aria-labelledby="report-chart-title">
      <h2 id="report-chart-title">Selisih mulai per mata acara</h2>
      <p :if={@plotted == []}>Belum ada waktu mulai aktual.</p>
      <p :if={@plotted != []} class="report-chart-key">
        Lebih cepat di kiri, lebih lambat di kanan.
      </p>
      <ol :if={@plotted != []}>
        <li :for={item <- @plotted}>
          <span>{item.title}</span>
          <.start_bar seconds={item.start_delta_seconds} extent={@extent} />
          <.delta seconds={item.start_delta_seconds} />
        </li>
      </ol>
    </section>
    """
  end

  attr :seconds, :integer, required: true
  attr :extent, :integer, required: true

  defp start_bar(assigns) do
    width = max(1, round(55 * abs(assigns.seconds) / assigns.extent))
    x = if assigns.seconds < 0, do: 60 - width, else: 60
    assigns = assign(assigns, width: width, x: x)

    ~H"""
    <svg viewBox="0 0 120 14" aria-hidden="true" focusable="false" class="report-start-bar">
      <line x1="60" x2="60" y1="0" y2="14" stroke="currentColor" />
      <circle :if={@seconds == 0} cx="60" cy="7" r="2" fill="currentColor" />
      <rect :if={@seconds != 0} x={@x} y="2" width={@width} height="10" fill="currentColor" />
    </svg>
    """
  end
end
