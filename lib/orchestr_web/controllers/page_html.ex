# Copyright (c) 2026 Vassel Goleyu. All rights reserved.
defmodule OrchestrWeb.PageHTML do
  @moduledoc """
  This module contains pages rendered by PageController.

  See the `page_html` directory for all templates available.
  """
  use OrchestrWeb, :html

  embed_templates "page_html/*"
end
