LLMDB.Test.GitHistoryFixture.clear_environment()

# Plumbline requires Elixir 1.20. On older versions, skip the API contracts.
unless Code.ensure_loaded?(Plumbline.APICase) do
  defmodule Plumbline.APICase do
    @moduledoc false
    defmacro __using__(opts) do
      quote do
        use ExUnit.Case, unquote(opts)
        import Plumbline.APICase
        @moduletag skip: "Plumbline requires Elixir 1.20"
        test "public API contract", do: :ok
      end
    end

    defmacro public_api(_module, _contract), do: nil
    defmacro internal(_module), do: nil
  end
end

ExUnit.start(capture_log: true, exclude: [:external])
