defmodule LLMDB.Schema.Overlay do
  @moduledoc false

  alias LLMDB.{Model, Provider}

  @type validation_error :: term()

  @doc """
  Validates a single provider map against the Provider schema.

  ## Examples

      iex> validate_provider(%{id: :openai})
      {:ok, %{id: :openai}}

      iex> validate_provider(%{id: "openai"})
      {:error, _}
  """
  @spec validate_provider(map()) :: {:ok, Provider.t()} | {:error, validation_error()}
  def validate_provider(map) when is_map(map) do
    Zoi.parse(Provider.schema(), map)
  end

  @doc """
  Validates a single model map against the Model schema.

  ## Examples

      iex> validate_model(%{id: "gpt-4o", provider: :openai})
      {:ok, %{id: "gpt-4o", provider: :openai, deprecated: false, aliases: []}}

      iex> validate_model(%{id: "gpt-4o"})
      {:error, _}
  """
  @spec validate_model(map()) :: {:ok, Model.t()} | {:error, validation_error()}
  def validate_model(map) when is_map(map) do
    Zoi.parse(Model.schema(), map)
  end

  @doc """
  Validates a provider map and returns a sparse overlay that preserves only the
  explicitly supplied fields plus required identity.
  """
  @spec validate_provider_overlay(map()) :: {:ok, map()} | {:error, validation_error()}
  def validate_provider_overlay(map) when is_map(map),
    do: validate_overlay(map, &validate_provider/1, [:id])

  @doc """
  Validates a model map and returns a sparse overlay that preserves only the
  explicitly supplied fields plus required identity.
  """
  @spec validate_model_overlay(map()) :: {:ok, map()} | {:error, validation_error()}
  def validate_model_overlay(map) when is_map(map),
    do: validate_overlay(map, &validate_model/1, [:id, :provider])

  defp validate_overlay(map, validator, required_keys) when is_map(map) do
    with {:ok, parsed} <- validator.(map) do
      {:ok, sparse_overlay(parsed, map, required_keys)}
    end
  end

  defp sparse_overlay(parsed, raw, required_keys) when is_map(raw) do
    parsed_map =
      case parsed do
        struct when is_struct(struct) -> Map.from_struct(struct)
        map when is_map(map) -> map
      end

    explicit =
      Enum.reduce(raw, %{}, fn {raw_key, raw_value}, acc ->
        case overlay_key(raw_key, parsed_map) do
          nil ->
            acc

          key ->
            parsed_value = Map.get(parsed_map, key)
            Map.put(acc, key, sparse_overlay_value(parsed_value, raw_value))
        end
      end)

    Enum.reduce(required_keys, explicit, fn key, acc ->
      if Map.has_key?(acc, key) or not Map.has_key?(parsed_map, key) do
        acc
      else
        Map.put(acc, key, Map.get(parsed_map, key))
      end
    end)
  end

  defp sparse_overlay_value(parsed_value, raw_value)

  defp sparse_overlay_value(parsed_value, raw_value)
       when is_map(parsed_value) and is_map(raw_value) do
    sparse_overlay(parsed_value, raw_value, [])
  end

  defp sparse_overlay_value(parsed_value, raw_value)
       when is_list(parsed_value) and is_list(raw_value) do
    if length(parsed_value) == length(raw_value) and
         Enum.all?(raw_value, &is_map/1) and
         Enum.all?(parsed_value, &is_map/1) do
      Enum.zip(parsed_value, raw_value)
      |> Enum.map(fn {parsed_item, raw_item} ->
        sparse_overlay(parsed_item, raw_item, [])
      end)
    else
      parsed_value
    end
  end

  defp sparse_overlay_value(parsed_value, _raw_value), do: parsed_value

  defp overlay_key(raw_key, parsed_map) when is_map(parsed_map) do
    cond do
      Map.has_key?(parsed_map, raw_key) ->
        raw_key

      is_binary(raw_key) ->
        case maybe_existing_atom(raw_key) do
          {:ok, atom_key} ->
            if Map.has_key?(parsed_map, atom_key), do: atom_key

          :error ->
            nil
        end

      is_atom(raw_key) ->
        string_key = Atom.to_string(raw_key)

        if Map.has_key?(parsed_map, string_key) do
          string_key
        end

      true ->
        nil
    end
  end

  defp maybe_existing_atom(key) when is_binary(key) do
    try do
      {:ok, String.to_existing_atom(key)}
    rescue
      ArgumentError -> :error
    end
  end
end
