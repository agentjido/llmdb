defmodule LLMDB.InstalledModels do
  @moduledoc false

  alias LLMDB.Model

  @directory "priv/llm_db/models"
  @schema "https://llmcatalog.dev/schemas/model/v1.json"
  @fields ~w(id provider provider_model_id name family release_date last_updated knowledge
             limits cost pricing modalities capabilities tags deprecated retired lifecycle
             catalog_only aliases execution)

  @doc "Return the relative directory for installed offer definitions."
  @spec directory() :: Path.t()
  def directory, do: @directory

  @doc "Return the application that owns installed offers, if configured."
  @spec configured_app() :: atom() | nil
  def configured_app, do: Application.get_env(:llm_db, :installed_models)

  @doc "Read the application's offers and their revisions after checking for conflicts with bundled rows."
  @spec load_indexed(atom(), [atom()], ({atom(), String.t()} -> boolean())) ::
          {:ok, [Model.t()], %{{atom(), String.t()} => String.t()}} | {:error, term()}
  def load_indexed(app, provider_ids, bundled?) do
    with {:ok, directory} <- application_directory(app),
         do: load_directory(directory, provider_ids, bundled?)
  end

  @doc "Validate each JSON file in order and reject duplicate or unsupported offers."
  @spec load_directory(Path.t(), [atom()], ({atom(), String.t()} -> boolean())) ::
          {:ok, [Model.t()], %{{atom(), String.t()} => String.t()}} | {:error, term()}
  def load_directory(directory, provider_ids, bundled?) do
    with {:ok, files} <- definition_files(directory),
         do: read_files(files, MapSet.new(provider_ids), bundled?)
  end

  @doc "Validate a model definition and return its model and source snapshot ID."
  @spec decode(binary()) :: {:ok, Model.t(), String.t()} | {:error, term()}
  def decode(content) do
    with {:ok,
          %{
            "$schema" => @schema,
            "schema_version" => 1,
            "snapshot_id" => snapshot_id,
            "model" => %{"provider" => provider, "id" => id} = attrs
          }}
         when is_binary(snapshot_id) and is_binary(provider) and is_binary(id) <-
           Jason.decode(content),
         true <- Regex.match?(~r/\A[0-9a-f]{64}\z/, snapshot_id),
         {:ok, model} <- Model.new(Map.take(attrs, @fields)) do
      {:ok, model, snapshot_id}
    else
      {:error, %Jason.DecodeError{}} -> {:error, :invalid_definition_json}
      {:error, _reason} = error -> error
      _invalid -> {:error, :invalid_model_definition}
    end
  end

  @doc "Build a filename from the provider and a digest of the exact model ID."
  @spec path(Path.t(), atom(), String.t()) :: Path.t()
  def path(directory, provider, id) do
    digest = :sha256 |> :crypto.hash(id) |> Base.encode16(case: :lower)
    Path.join(directory, "#{provider}-#{digest}.json")
  end

  @doc "Return the provider and canonical model ID used to detect duplicate offers."
  @spec identity(Model.t()) :: {atom(), String.t()}
  def identity(%{provider: provider, id: id}), do: {provider, id}

  defp application_directory(app) when is_atom(app) do
    case :code.lib_dir(app) do
      {:error, :bad_name} -> {:error, {:unknown_installed_models_app, app}}
      path -> {:ok, Path.join(List.to_string(path), @directory)}
    end
  end

  defp application_directory(app), do: {:error, {:unknown_installed_models_app, app}}

  defp definition_files(directory) do
    case File.ls(directory) do
      {:ok, files} ->
        files = files |> Enum.filter(&String.ends_with?(&1, ".json")) |> Enum.sort()
        {:ok, Enum.map(files, &Path.join(directory, &1))}

      {:error, :enoent} ->
        {:ok, []}

      {:error, reason} ->
        {:error, {:installed_model_file, directory, reason}}
    end
  end

  defp read_files(files, providers, bundled) do
    result =
      Enum.reduce_while(files, {:ok, [], %{}}, fn path, {:ok, models, seen} ->
        with {:ok, content} <- File.read(path),
             {:ok, model, snapshot_id} <- decode(content),
             key = identity(model),
             :ok <- check_identity(key, providers, bundled, seen) do
          {:cont, {:ok, [model | models], Map.put(seen, key, {path, snapshot_id})}}
        else
          {:error, reason} -> {:halt, {:error, {:installed_model_file, path, reason}}}
        end
      end)

    case result do
      {:ok, models, seen} ->
        revisions = Map.new(seen, fn {key, {_path, id}} -> {key, id} end)
        {:ok, Enum.reverse(models), revisions}

      error ->
        error
    end
  end

  defp check_identity({provider, _id} = key, providers, bundled?, seen) do
    cond do
      bundled?.(key) -> {:error, {:bundled_offer, key}}
      previous = Map.get(seen, key) -> {:error, {:duplicate_offer, key, elem(previous, 0)}}
      MapSet.member?(providers, provider) -> :ok
      true -> {:error, {:unsupported_offer_provider, provider}}
    end
  end

  @doc "Describe the invalid file and how to resolve an installation conflict."
  @spec error_message(Path.t(), term()) :: String.t()
  def error_message(path, {:bundled_offer, {provider, id}}) do
    source = Path.join(@directory, Path.basename(path))

    "#{provider}:#{id} is already in the base catalog. Remove #{source} from the application source and rebuild."
  end

  def error_message(path, {:duplicate_offer, {provider, id}, other_path}) do
    "#{provider}:#{id} is installed in both #{other_path} and #{path}. Keep one file and retry."
  end

  def error_message(path, :already_installed),
    do: "#{path} already exists. Review or remove it first."

  def error_message(path, reason), do: "#{path}: #{inspect(reason)}"
end
