defmodule LLMDB.ApplicationTest do
  use ExUnit.Case, async: false

  test "the application starts its Finch instance" do
    assert {:ok, _} = Application.ensure_all_started(:llm_db)
    assert is_pid(Process.whereis(LLMDB.Finch))
  end

  test "concurrent first queries establish a usable catalog" do
    LLMDB.PackagedLookup.clear()

    1..16
    |> Task.async_stream(fn _ -> LLMDB.model("openai:gpt-6.2-sol") end)
    |> Enum.each(fn answer ->
      assert {:ok, {:ok, %LLMDB.Model{id: "gpt-6.2-sol"}}} = answer
    end)
  end
end
