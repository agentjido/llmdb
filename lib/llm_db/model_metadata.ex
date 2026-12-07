defmodule LLMDB.ModelMetadata do
  @moduledoc false

  alias LLMDB.{InstalledModels, Model, Spec}
  alias LLMDB.Generated.ProviderRegistry

  @origin "https://llmcatalog.dev/api/v1/models"
  @max_bytes 65_536
  @fields ~w(id provider name release_date last_updated knowledge limits cost pricing
             modalities capabilities tags deprecated retired lifecycle catalog_only aliases)

  def fetch(spec, opts, origin \\ @origin) do
    with {:ok, {provider, id}, body} <- fetch_document(spec, opts, origin, "") do
      decode(body, Atom.to_string(provider), id)
    end
  end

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
         {:ok, body} <- request("#{origin}/#{provider}/#{path}#{query}", timeout, opts[:plug]) do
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

  defp request(url, timeout, plug) do
    options = [
      retry: false,
      redirect: false,
      raw: true,
      compressed: false,
      connect_options: [timeout: timeout],
      receive_timeout: timeout,
      headers: [accept: "application/json"],
      into: fn {:data, chunk}, {request, response} ->
        receive_chunk(request, response, chunk)
      end
    ]

    options = if plug, do: Keyword.put(options, :plug, plug), else: options

    case request_with_timeout(url, options, timeout) do
      {:ok, %{body: :response_too_large}} ->
        {:error, :response_too_large}

      {:ok, %{status: 200, body: body}} when is_binary(body) and byte_size(body) <= @max_bytes ->
        {:ok, body}

      {:ok, %{status: 200}} ->
        {:error, :response_too_large}

      {:ok, %{status: 404}} ->
        {:error, :not_found}

      {:ok, %{status: status}} ->
        {:error, {:unexpected_status, status}}

      {:error, %Req.TransportError{reason: :timeout}} ->
        {:error, :timeout}

      {:error, reason} ->
        {:error, {:request_failed, reason}}
    end
  end

  defp request_with_timeout(url, options, timeout) do
    task =
      Task.async(fn ->
        try do
          Req.get(url, options)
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
        {:error, %Req.TransportError{reason: :timeout}}
    end
  end

  defp receive_chunk(request, response, chunk) do
    current = response.body || ""

    if byte_size(current) + byte_size(chunk) > @max_bytes do
      {:halt, {request, %{response | body: :response_too_large}}}
    else
      {:cont, {request, %{response | body: current <> chunk}}}
    end
  end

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
