defmodule LLMDB.Maintenance.LocalSource do
  @moduledoc false

  require Logger

  @doc "Read local provider and model files, logging errors for individual invalid files."
  @spec load(map()) :: {:ok, map()} | {:error, term()}
  def load(opts), do: load_directory(opts, false)

  @doc "Load local overrides and fail the scan if a required file cannot be parsed."
  @spec load_strict(map()) :: {:ok, map()} | {:error, term()}
  def load_strict(opts), do: load_directory(opts, true)

  defp load_directory(%{dir: dir} = opts, strict?) when is_binary(dir) do
    file_reader = Map.get(opts, :file_reader, &File.read!/1)
    dir_reader = Map.get(opts, :dir_reader, &File.ls!/1)

    if File.dir?(dir) do
      scan_directory(dir, file_reader, dir_reader, strict?)
    else
      {:error, :directory_not_found}
    end
  end

  defp load_directory(_opts, _strict?), do: {:error, :dir_required}

  # Private helpers

  defp scan_directory(dir, file_reader, dir_reader, strict?) do
    provider_dirs = dir_reader.(dir)

    data =
      Enum.reduce(provider_dirs, %{}, fn subdir, acc ->
        subdir_path = Path.join(dir, subdir)

        if File.dir?(subdir_path) do
          scan_provider_directory(subdir_path, subdir, acc, file_reader, dir_reader, strict?)
        else
          acc
        end
      end)

    {:ok, data}
  rescue
    e ->
      Logger.error("Failed to scan local directory #{dir}: #{inspect(e)}")
      {:error, {:scan_failed, e}}
  catch
    {:invalid_local_input, path, error} -> {:error, {:invalid_local_input, path, error}}
  end

  defp scan_provider_directory(provider_dir, provider_id, acc, file_reader, dir_reader, strict?) do
    files = dir_reader.(provider_dir)

    # Convert provider_id string to atom for canonical format
    provider_atom = String.to_atom(provider_id)
    provider_data = %{id: provider_atom, models: []}

    result =
      Enum.reduce(files, provider_data, fn file, provider_acc ->
        if String.ends_with?(file, ".toml") do
          file_path = Path.join(provider_dir, file)
          load_toml_file(file_path, provider_atom, file, provider_acc, file_reader, strict?)
        else
          provider_acc
        end
      end)

    Map.put(acc, provider_id, result)
  rescue
    e ->
      if strict?, do: throw({:invalid_local_input, provider_dir, Exception.message(e)})
      Logger.warning("Failed to scan provider directory #{provider_dir}: #{inspect(e)}")
      acc
  end

  defp load_toml_file(file_path, provider_atom, filename, provider_data, file_reader, strict?) do
    content = file_reader.(file_path)
    decoded = Toml.decode!(content)

    # Provider definition file (always named "provider.toml")
    if filename == "provider.toml" do
      # Atomize keys for provider data
      atomized = atomize_map(decoded)
      Map.merge(provider_data, atomized)
    else
      # Model definition file - atomize keys and ensure provider is set
      model =
        decoded
        |> atomize_map()
        |> Map.put(:provider, provider_atom)

      %{provider_data | models: [model | provider_data.models]}
    end
  rescue
    e ->
      if strict?, do: throw({:invalid_local_input, file_path, Exception.message(e)})
      Logger.warning("Failed to parse TOML file #{file_path}: #{inspect(e)}")
      provider_data
  end

  # Recursively atomize string keys in maps
  defp atomize_map(map) when is_map(map) do
    Map.new(map, fn {key, value} ->
      atom_key = if is_binary(key), do: String.to_atom(key), else: key
      {atom_key, atomize_value(value)}
    end)
  end

  defp atomize_value(map) when is_map(map), do: atomize_map(map)
  defp atomize_value(list) when is_list(list), do: Enum.map(list, &atomize_value/1)
  defp atomize_value(value), do: value
end
