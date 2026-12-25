defmodule LLMDB.Checks.Catalog do
  @moduledoc false
  @behaviour Plumbline.Plugin

  alias Plumbline.{Check, Command}

  # Read the local catalog strictly and reproduce its revision from source.
  @impl true
  def check, do: Check.new!(:required, "catalog", equals: 0)

  @impl true
  def command, do: Command.mix(["catalog.verify"])
end
