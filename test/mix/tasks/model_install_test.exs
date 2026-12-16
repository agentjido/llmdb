defmodule LLMDB.ModelInstallTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias LLMDB.{InstalledModels, ModelMetadata}
  alias Mix.Tasks.LlmDb.Model.Install

  @moduletag :tmp_dir
  @revision String.duplicate("a", 64)
  @id "test-offer-outside-catalog"
  @specification "openai:" <> @id

  setup_all do
    :ok = :meck.new(ModelMetadata, [:no_link])
    on_exit(fn -> :meck.unload(ModelMetadata) end)
    :ok = :meck.new(InstalledModels, [:passthrough, :no_link])
    on_exit(fn -> :meck.unload(InstalledModels) end)
    :ok
  end

  setup %{tmp_dir: dir} do
    previous = Application.fetch_env(:llm_db, :installed_models)
    Application.put_env(:llm_db, :installed_models, :llm_db)

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:llm_db, :installed_models, value)
        :error -> Application.delete_env(:llm_db, :installed_models)
      end
    end)

    :ok = :meck.reset([InstalledModels, ModelMetadata])
    :meck.expect(ModelMetadata, :fetch_definition, fn _ -> flunk("unexpected download") end)
    directory = Path.join(dir, InstalledModels.directory())
    :meck.expect(InstalledModels, :directory, fn -> directory end)
    on_exit(fn -> :meck.delete(InstalledModels, :directory, 0) end)
    %{directory: directory, path: InstalledModels.path(directory, :openai, @id)}
  end

  test "installs an offer once under the consuming application and preserves the revision", %{
    path: path,
    directory: directory
  } do
    body = definition(@id)
    assert {:ok, model, @revision} = InstalledModels.decode(body)

    :meck.expect(ModelMetadata, :fetch_definition, fn {:openai, @id} ->
      {:ok, model, @revision, body}
    end)

    assert capture_io(fn -> Install.run([@specification]) end) =~ @revision
    assert File.ls!(directory) == [Path.basename(path)]
    assert File.read!(path) == body <> "\n"
    assert_raise Mix.Error, ~r/offer_already_installed/, fn -> Install.run([@specification]) end
    assert :meck.num_calls(ModelMetadata, :fetch_definition, 1) == 1
  end

  test "a file created during download is never overwritten", %{path: path, directory: directory} do
    :meck.expect(ModelMetadata, :fetch_definition, fn _ ->
      File.mkdir_p!(directory)
      File.write!(path, "another install")
      {:ok, %{}, @revision, definition(@id)}
    end)

    assert_raise Mix.Error, ~r/already exists/, fn -> Install.run([@specification]) end
    assert File.read!(path) == "another install"
    assert File.ls!(directory) == [Path.basename(path)]
  end

  test "invalid, duplicate, or conflicting local files block installation before download", %{
    path: path,
    directory: directory
  } do
    File.mkdir_p!(directory)

    for {content, reason} <- [
          {"{", ~r/invalid_definition_json/},
          {"{}", ~r/invalid_model_definition/},
          {definition("different"), ~r/already exists/}
        ] do
      File.write!(path, content)
      assert_raise Mix.Error, reason, fn -> Install.run([@specification]) end
      assert File.read!(path) == content
    end

    File.cp!(path, Path.join(directory, "second.json"))
    assert_raise Mix.Error, ~r/installed in both/, fn -> Install.run([@specification]) end
    assert :meck.num_calls(ModelMetadata, :fetch_definition, 1) == 0
  end

  test "usage, project configuration, bundled offers, and unknown providers are checked locally" do
    assert_raise Mix.Error, ~r/Usage/, fn -> Install.run([]) end

    assert_raise Mix.Error, ~r/unknown_provider/, fn ->
      Install.run(["made-up-provider:model"])
    end

    assert_raise Mix.Error, ~r/already in the base catalog/, fn ->
      Install.run(["openai:gpt-6.2-sol"])
    end

    Application.delete_env(:llm_db, :installed_models)
    assert_raise Mix.Error, ~r/installed_models: :llm_db/, fn -> Install.run([@specification]) end
    assert :meck.num_calls(ModelMetadata, :fetch_definition, 1) == 0
  end

  defp definition(id) do
    Jason.encode!(%{
      "$schema" => "https://llmcatalog.dev/schemas/model/v1.json",
      "schema_version" => 1,
      "snapshot_id" => @revision,
      "model" => %{"provider" => "openai", "id" => id}
    })
  end
end
