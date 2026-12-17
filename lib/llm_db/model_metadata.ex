defmodule LLMDB.ModelMetadata do
  @moduledoc false

  alias LLMDB.Generated.ProviderRegistry
  alias LLMDB.InstalledModels
  alias LLMDB.Model
  alias LLMDB.Spec

  @origin "https://llmcatalog.dev/api/v1/models"
  @max_bytes 65_536
  @fields ~w(id provider name release_date last_updated knowledge limits cost pricing
             modalities capabilities tags deprecated retired lifecycle catalog_only aliases)

  @doc "Fetch public metadata for an exact offer and verify the response identity."
  @spec fetch(String.t() | {atom() | String.t(), String.t()}, keyword(), String.t()) ::
          {:ok, Model.t()} | {:error, term()}
  def fetch(spec, opts, origin \\ @origin) do
    with {:ok, {provider, id}, body} <- fetch_document(spec, opts, origin, "") do
      decode(body, Atom.to_string(provider), id)
    end
  end

  @doc "Fetch an installable offer and return the validated model, revision and original JSON."
  @spec fetch_definition(String.t() | {atom() | String.t(), String.t()}, keyword(), String.t()) ::
          {:ok, Model.t(), String.t(), binary()} | {:error, term()}
  def fetch_definition(spec, opts \\ [], origin \\ @origin) do
    with {:ok, {provider, id}, body} <- fetch_document(spec, opts, origin, "?format=definition"),
         {:ok, %Model{provider: ^provider, id: ^id} = model, revision} <-
           InstalledModels.decode(body) do
      {:ok, model, revision, body}
    else
      {:ok, %Model{}, _revision} -> {:error, :unexpected_offer_identity}
      {:error, _reason} = error -> error
    end
  end

  defp fetch_document(spec, opts, origin, query) do
    timeout = Keyword.get(opts, :timeout, 5_000)

    with true <- is_integer(timeout) and timeout in 1..30_000,
         {:ok, {provider, id}} <- Spec.parse_registered_spec(spec),
         {:ok, ^provider} <- ProviderRegistry.fetch(Atom.to_string(provider)),
         {:ok, path} <- encode_path(id),
         {:ok, body} <- request("#{origin}/#{provider}/#{path}#{query}", timeout) do
      {:ok, {provider, id}, body}
    else
      false -> {:error, :invalid_timeout}
      :error -> {:error, :unknown_provider}
      error -> error
    end
  end

  defp encode_path(id) do
    parts = String.split(id, "/")

    if byte_size(id) in 1..512 and Enum.all?(parts, &(&1 not in ["", ".", ".."])) do
      {:ok, Enum.map_join(parts, "/", &URI.encode(&1, fn char -> URI.char_unreserved?(char) end))}
    else
      {:error, :invalid_model_id}
    end
  end

  defp request(url, timeout) do
    request = Finch.build(:get, url, [{"accept", "application/json"}])

    case request_with_timeout(request, timeout) do
      {:ok, {_status, :response_too_large}} ->
        {:error, :response_too_large}

      {:ok, {200, body}} ->
        {:ok, body}

      {:ok, {404, _body}} ->
        {:error, :not_found}

      {:ok, {status, _body}} ->
        {:error, {:unexpected_status, status}}

      {:error, :timeout} ->
        {:error, :timeout}

      {:error, reason} ->
        {:error, {:request_failed, reason}}
    end
  end

  defp request_with_timeout(request, timeout) do
    task =
      Task.async(fn ->
        try do
          case Finch.stream_while(request, LLMDB.Finch, {nil, ""}, &receive_chunk/2,
                 receive_timeout: timeout
               ) do
            {:ok, _response} = result -> result
            {:error, %{reason: :timeout}, _response} -> {:error, :timeout}
            {:error, reason, _response} -> {:error, reason}
          end
        rescue
          error -> {:error, error}
        catch
          :exit, reason -> {:error, reason}
        end
      end)

    case Task.yield(task, timeout) do
      {:ok, response} ->
        response

      nil ->
        Task.shutdown(task, :brutal_kill)
        {:error, :timeout}
    end
  end

  defp receive_chunk({:status, status}, {_status, body}), do: {:cont, {status, body}}

  defp receive_chunk({:data, chunk}, {status, body}) do
    if byte_size(body) + byte_size(chunk) > @max_bytes do
      {:halt, {status, :response_too_large}}
    else
      {:cont, {status, body <> chunk}}
    end
  end

  defp receive_chunk(_event, response), do: {:cont, response}

  defp decode(body, provider, id) do
    with {:ok,
          %{
            "schema_version" => 1,
            "snapshot_id" => snapshot_id,
            "model" => %{"provider" => ^provider, "id" => ^id} = model
          }} <- Jason.decode(body),
         true <- is_binary(snapshot_id) and Regex.match?(~r/\A[0-9a-f]{64}\z/, snapshot_id),
         {:ok, %Model{} = validated} <- Model.new(Map.take(model, @fields)) do
      {:ok, validated}
    else
      _ -> {:error, :invalid_model_metadata}
    end
  end
end
