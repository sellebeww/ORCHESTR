# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Reports do
  @moduledoc "Reads reports from a single authorized event snapshot."

  alias Orchestr.Accounts.User
  alias Orchestr.Events
  alias Orchestr.Events.Policy
  alias Orchestr.Reports.Calculator

  @doc "Builds a report at the same revision and server time as its authorized event view."
  @spec fetch(Ecto.UUID.t(), User.t()) :: {:ok, map()} | {:error, atom()}
  def fetch(event_id, %User{} = user) do
    with {:ok, view} <- Events.view(event_id, user),
         true <- Policy.can?(view.actor, :view_report, view.event) do
      tolerance = Application.fetch_env!(:orchestr, :report_tolerance_seconds)

      report =
        Calculator.compute(view.event, view.items,
          now: view.server_now,
          tolerance_seconds: tolerance
        )

      {:ok,
       Map.merge(report, %{
         event: view.event,
         actor: view.actor,
         generated_at: view.server_now,
         tolerance_seconds: tolerance
       })}
    else
      false -> {:error, :forbidden}
      {:error, _reason} = error -> error
    end
  end
end
