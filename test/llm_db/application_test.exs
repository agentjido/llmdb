defmodule LLMDB.ApplicationTest do
  use ExUnit.Case, async: false

  test "the application has no supervisor or long-running processes" do
    assert {:ok, _} = Application.ensure_all_started(:llm_db)
    assert Application.spec(:llm_db, :mod) in [nil, []]
    refute Process.whereis(LLMDB.Supervisor)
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
