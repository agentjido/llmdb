defmodule Mix.Tasks.LlmDb.Model.Install do
  use Mix.Task

  alias LLMDB.{Config, InstalledModels, Loader, ModelMetadata, PackagedLookup, Spec}

  @shortdoc "Installs one LLMCatalog offer in the current app"

  @moduledoc """
  Installs one exact provider offer from LLMCatalog for offline use.

      mix llm_db.model.install albert:gpt-oss-120b

  Set `config :llm_db, installed_models: :your_app` once. Commit the resulting
  file under `priv/llm_db/models/` and rebuild the application release.
  """

  @impl true
  def run([spec]) do
    Mix.Task.run("app.config")
    app = Mix.Project.config()[:app]

    if is_nil(app) or app != InstalledModels.configured_app() do
      Mix.raise("Set config :llm_db, installed_models: #{inspect(app)} in the application first.")
    end

    directory = Path.expand(InstalledModels.directory(), Path.dirname(Mix.Project.project_file()))

    with {:ok, {provider, id}} <- Spec.parse_registered_spec(spec),
         path = InstalledModels.path(directory, provider, id),
         :ok <- check_base({provider, id}, path),
         {:ok, _applications} <- Application.ensure_all_started(:req),
         {:ok, _model, revision, body} <- ModelMetadata.fetch_definition({provider, id}),
         :ok <- write_new(path, body) do
      Mix.shell().info(
        "Installed #{provider}:#{id} from #{revision}. Commit #{Path.relative_to_cwd(path)}."
      )
    else
      {:error, :already_bundled} ->
        Mix.raise("#{spec} is already in the base catalog. Use it directly.")

      {:error, {:unsupported_offer_provider, provider}} ->
        Mix.raise("Update LLMDB to a version that includes #{provider} and retry.")

      {:error, {:installed_model_file, path, reason}} ->
        Mix.raise(InstalledModels.error_message(path, reason))

      {:error, {path, reason}} when is_binary(path) ->
        Mix.raise(InstalledModels.error_message(path, reason))

      {:error, reason} ->
        Mix.raise("Could not install #{spec}: #{inspect(reason)}")
    end
  end

  def run(_args), do: Mix.raise("Usage: mix llm_db.model.install provider:model")

  defp check_base({provider, _id} = key, path) do
    with_base_offers(fn providers, bundled? ->
      with {:ok, _models, installed} <-
             InstalledModels.load_directory(Path.dirname(path), providers, bundled?) do
        cond do
          bundled?.(key) ->
            {:error, :already_bundled}

          provider not in providers ->
            {:error, {:unsupported_offer_provider, provider}}

          Map.has_key?(installed, key) ->
            {:error, {:offer_already_installed, key}}

          File.exists?(path) ->
            {:error, {path, :already_installed}}

          true ->
            :ok
        end
      end
    end)
  end

  defp with_base_offers(fun) do
    if Loader.snapshot_source([]) == :packaged and Config.get().custom in [%{}, nil] do
      PackagedLookup.with_base_offers(fun)
    else
      with {:ok, catalog} <- Loader.load(installed_models: nil, allow: :all, deny: []) do
        bundled = MapSet.new(catalog.base_models, &InstalledModels.identity/1)
        fun.(Map.keys(catalog.providers_by_id), &MapSet.member?(bundled, &1))
      end
    end
  end

  defp write_new(path, body) do
    directory = Path.dirname(path)
    temp = Path.join(directory, ".install-" <> Base.url_encode64(:crypto.strong_rand_bytes(12)))

    result =
      with :ok <- File.mkdir_p(directory),
           :ok <- File.write(temp, body <> "\n", [:exclusive]) do
        File.ln(temp, path)
      end

    File.rm(temp)

    case result do
      :ok -> :ok
      {:error, :eexist} -> {:error, {path, :already_installed}}
      {:error, reason} -> {:error, {path, reason}}
    end
  end
end
