defmodule Mix.Tasks.Compile.LlmDbPrepared do
  @moduledoc """
  Prepares the packaged snapshot's structs when `llm_db` is compiled.

  Runs after the Elixir compiler. It reads and checks
  `priv/llm_db/snapshot.json` once and writes every provider's and model's
  struct to `priv/llm_db/prepared`, so that loading the catalog at runtime
  reads structs instead of decoding and validating the whole snapshot at every
  boot. A release carries the files with the rest of `priv`.

  The step does nothing when the files are current, and it never fails a
  build: when the snapshot doesn't load or the directory can't be written, the
  catalog is loaded from the snapshot at runtime as before.

  Set `config :llm_db, prepared: false` to skip it.
  """
  use Mix.Task.Compiler

  alias LLMDB.Prepared

  @recursive true

  @impl Mix.Task.Compiler
  def run(_args) do
    version = Mix.Project.config()[:version]
    dir = Prepared.dir()

    cond do
      not Prepared.enabled?() ->
        {:noop, []}

      Prepared.current?(dir, version) ->
        {:noop, []}

      true ->
        case Prepared.build(dir, version) do
          :ok ->
            {:ok, []}

          {:error, reason} ->
            Mix.shell().info(
              "llm_db: the packaged snapshot was not prepared (#{inspect(reason)}); " <>
                "it will be read at runtime"
            )

            {:noop, []}
        end
    end
  end

  @impl Mix.Task.Compiler
  def manifests, do: [Path.join(Prepared.dir(), "manifest.etf")]

  @impl Mix.Task.Compiler
  def clean do
    File.rm_rf(Prepared.dir())
    :ok
  end
end
