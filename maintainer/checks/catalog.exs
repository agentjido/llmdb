defmodule LLMDB.Checks.Catalog do
  @moduledoc false
  @behaviour Plumbline.Plugin

  alias Plumbline.Contract.{Context, Spec}

  @impl true
  @spec plan(Context.t(), keyword()) :: {:ok, Spec.t()}
  def plan(_context, []) do
    {:ok,
     %Spec{
       args: ["catalog.verify"],
       description: "Read the local catalog strictly and reproduce its revision from source.",
       inputs: [glob: "maintainer/**/*"]
     }}
  end
end
