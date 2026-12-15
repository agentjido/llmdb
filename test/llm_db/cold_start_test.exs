defmodule LLMDB.ColdStartTest do
  use ExUnit.Case, async: false

  test "a fresh VM resolves a packaged string provider on first lookup" do
    ebin_paths =
      Mix.Project.build_path()
      |> Path.join("lib/*/ebin")
      |> Path.wildcard()

    assert ebin_paths != [], "test build has no ebin paths"

    script = """
    if :code.is_loaded(LLMDB.Archive) do
      raise "fresh VM loaded the catalog before first lookup"
    end

    {:ok, model} = LLMDB.model("openai:gpt-6.2-sol")

    if model.provider != :openai do
      raise "first lookup returned the wrong provider"
    end

    if :code.is_loaded(LLMDB.Archive) do
      raise "first lookup loaded the full catalog"
    end

    providers = LLMDB.providers()
    [_ | _] = providers
    Enum.each(providers, fn provider ->
      Enum.each(LLMDB.models(provider.id), fn %LLMDB.Model{} -> :ok end)
    end)
    false = :code.is_loaded(LLMDB.Snapshot)
    false = :code.is_loaded(Jason)
    {:file, _} = :code.is_loaded(Msgpax)
    IO.puts("cold-string-lookup-ok")
    """

    args = Enum.flat_map(ebin_paths, &["-pa", &1]) ++ ["-e", script]
    elixir = System.find_executable("elixir") || flunk("elixir executable was not found")

    {output, status} =
      System.cmd(elixir, args,
        cd: File.cwd!(),
        stderr_to_stdout: true
      )

    assert status == 0, output
    assert output =~ "cold-string-lookup-ok"
  end
end
