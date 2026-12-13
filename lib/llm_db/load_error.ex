defmodule LLMDB.LoadError do
  @moduledoc """
  Raised when lazy catalog initialization fails on the first public query.

  Single-record queries return integrity errors as `{:error, reason}` tuples.
  """

  defexception [:reason]

  @impl true
  def message(%__MODULE__{reason: {:installed_model_file, path, reason}}) do
    LLMDB.InstalledModels.error_message(path, reason)
  end

  def message(%__MODULE__{reason: reason}) do
    "could not initialize the llm_db catalog: #{inspect(reason)}"
  end
end
