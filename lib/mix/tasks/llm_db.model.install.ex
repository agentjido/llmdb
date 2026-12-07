defmodule Mix.Tasks.LlmDb.Model.Install do
  use Mix.Task

  alias LLMDB.{InstalledModels, Loader, ModelMetadata, Spec}

  @shortdoc "Installs one LLMCatalog offer in the current app"

  @moduledoc """
  Installs one exact provider offer from LLMCatalog for offline use.

      mix llm_db.model.install amazon_bedrock:us.amazon.ergo-1.0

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
         :ok <- check_base(provider, id, path),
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

  defp check_base(provider, id, path) do
    with {:ok, catalog} <- Loader.load(installed_models: nil, allow: :all, deny: []),
         {:ok, _models, installed} <-
           InstalledModels.load_directory(
             Path.dirname(path),
             catalog.providers,
             catalog.base_models,
             []
           ) do
      cond do
        Enum.any?(catalog.base_models, &(&1.provider == provider and &1.id == id)) ->
          {:error, :already_bundled}

        not Map.has_key?(catalog.providers_by_id, provider) ->
          {:error, {:unsupported_offer_provider, provider}}

        Map.has_key?(installed, {provider, id}) ->
          {:error, {:offer_already_installed, {provider, id}}}

        File.exists?(path) ->
          {:error, {path, :already_installed}}

        true ->
          :ok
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
