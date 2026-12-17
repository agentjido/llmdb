defmodule LLMDB.Examples.LookupTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @tag :example
  test "the script prints the exact row and the bundled revision" do
    revision = LLMDB.loaded_catalog_revision()
    path = Path.expand("../../../../examples/01_catalog/01_01_lookup/lookup.exs", __DIR__)

    assert capture_io(fn -> Code.require_file(path) end) ==
             "openai:gpt-6.2-sol #{revision.snapshot_id}\n"
  end
end
