# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule Orchestr.Events.Actor do
  @moduledoc "An authenticated identity and its authorized role for an event."

  alias Orchestr.Accounts.User

  @enforce_keys [:kind]
  defstruct [:kind, :user_id, :event_id, :view_role]

  @type t :: %__MODULE__{
          kind: :owner | :controller | :editor | :crew | :anonymous,
          user_id: Ecto.UUID.t() | nil,
          event_id: Ecto.UUID.t() | nil,
          view_role: atom() | nil
        }

  @doc "Builds an owner candidate. Policy verifies ownership against the event."
  @spec owner(User.t()) :: t()
  def owner(%User{id: id}), do: %__MODULE__{kind: :owner, user_id: id}
end
