# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.RundownDocumentHTML do
  @moduledoc "Renders the already-authorized rundown as a standalone HTML document."

  use OrchestrWeb, :html

  import OrchestrWeb.EventComponents
  alias Orchestr.Crew.View, as: CrewView
  alias Orchestr.Events.Event
  alias Orchestr.Events.View, as: MemberView

  @external_resource Path.join(__DIR__, "rundown_document_html/document.css")
  @stylesheet File.read!(@external_resource)
  @stylesheet_hash Base.encode64(:crypto.hash(:sha256, @stylesheet))
  @csp "default-src 'none'; style-src 'sha256-#{@stylesheet_hash}'; base-uri 'none'; form-action 'none'"

  embed_templates "rundown_document_html/*.html"

  @doc "Allows only the bundled stylesheet and blocks network requests."
  def content_security_policy, do: @csp <> "; frame-ancestors 'none'"

  defp document_policy, do: @csp
  defp document_styles, do: raw("<style>" <> @stylesheet <> "</style>")

  @doc "Selects the printable fields from an authorized view."
  def rows(%MemberView{items: items, schedule: schedule}) do
    Enum.zip_with(items, schedule, fn item, row ->
      item
      |> Map.take([
        :title,
        :status,
        :planned_duration_seconds,
        :person_in_charge,
        :notes,
        :role_notes
      ])
      |> Map.merge(Map.take(row, [:planned_start, :projected_start]))
    end)
  end

  def rows(%CrewView{items: items}), do: items

  @doc "Builds a filesystem-safe ASCII attachment name using the event's timezone."
  def snapshot_filename(view) do
    slug = Event.filename_slug(view.event.name)
    stamp = local_time(view.server_now, view.event.timezone, "%Y%m%d-%H%M")
    "orchestr-#{slug}-#{stamp}.html"
  end
end
