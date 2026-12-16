defmodule LLMDB.Normalize do
  @moduledoc """
  Complete normalization utilities for raw data into consistent formats.

  This module handles ALL normalization in one place:
  - Provider IDs: string → atom (with separator → underscore conversion)
  - Model providers: string → atom
  - Modalities: string → atom (from valid set)
  - Tags: map → list, nil → []
  - Dates: DateTime/Date → ISO8601 string
  - Removing nil values from maps

  Resolves packaged providers through a generated registry and uses
  `String.to_existing_atom/1` for trusted custom providers. Uses
  `String.to_atom/1` only in unsafe mode during build-time Mix tasks.
  """

  alias LLMDB.Generated.ProviderRegistry

  @doc """
  Normalizes a provider ID to an atom.

  Converts binary provider IDs to atoms, handling hyphens and dots by converting
  them to underscores. At runtime, it accepts providers from the generated
  package registry or atoms that trusted custom configuration already created.

  ## Examples

      iex> LLMDB.Normalize.normalize_provider_id("google-vertex")
      {:ok, :google_vertex}

      iex> LLMDB.Normalize.normalize_provider_id(:openai)
      {:ok, :openai}

      iex> LLMDB.Normalize.normalize_provider_id("malicious#{String.duplicate("a", 1000)}")
      {:error, :bad_provider}
  """
  @spec normalize_provider_id(binary() | atom()) ::
          {:ok, atom()} | {:error, :bad_provider | :unknown_provider}
  def normalize_provider_id(provider_id) when is_atom(provider_id) do
    {:ok, provider_id}
  end

  def normalize_provider_id(provider_id) when is_binary(provider_id) do
    with {:ok, key} <- normalize_provider_key(provider_id), do: convert_to_atom(key)
  end

  def normalize_provider_id(_), do: {:error, :bad_provider}

  @doc false
  @spec normalize_provider_key(binary()) :: {:ok, String.t()} | {:error, :bad_provider}
  def normalize_provider_key(provider_id) when is_binary(provider_id) do
    if valid_provider_string?(provider_id) do
      {:ok, String.replace(provider_id, ["-", "."], "_")}
    else
      {:error, :bad_provider}
    end
  end

  # Convert string to atom, using safe conversion unless unsafe is explicitly allowed
  defp convert_to_atom(str) do
    case ProviderRegistry.fetch(str) do
      {:ok, atom} -> {:ok, atom}
      :error -> existing_provider_atom(str)
    end
  end

  # Custom providers can be declared by trusted runtime configuration. Accept
  # their atoms only after another trusted code path has created them.
  defp existing_provider_atom(str) do
    {:ok, String.to_existing_atom(str)}
  rescue
    ArgumentError -> {:error, :unknown_provider}
  end

  defp valid_provider_string?(str) when is_binary(str) do
    byte_size(str) > 0 and
      byte_size(str) <= 255 and
      String.match?(str, ~r/^[a-z0-9_.-]+$/i)
  end
end
