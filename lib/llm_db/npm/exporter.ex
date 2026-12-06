defmodule LLMDB.NPM.Exporter do
  @moduledoc false

  @spec export!(String.t(), keyword()) :: map()
  defdelegate export!(output_dir, opts \\ []), to: LLMDB.Maintenance.NPMExport
end
