# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Crew.Grant do
  @moduledoc "A link reference established through a verified browser session."

  @enforce_keys [:event_id, :link_id]
  defstruct @enforce_keys
  @type t :: %__MODULE__{event_id: Ecto.UUID.t(), link_id: Ecto.UUID.t()}
end
