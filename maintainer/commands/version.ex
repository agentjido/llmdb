defmodule LLMDB.Maintenance.Commands.Version do
  @moduledoc false

  def run(_args) do
    mix_exs_path = "mix.exs"
    content = File.read!(mix_exs_path)

    current_version = extract_version(content)
    new_version = compute_next_version(current_version)

    updated = Regex.replace(~r/@version ".*"/, content, "@version \"#{new_version}\"")

    File.write!(mix_exs_path, updated)
    Mix.shell().info("Updated version: #{current_version} → #{new_version}")
  end

  defp extract_version(content) do
    case Regex.run(~r/@version "([^"]+)"/, content) do
      [_, version] -> version
      _ -> "0.0.0"
    end
  end

  defp compute_next_version(current_version) do
    today = Date.utc_today()
    current_year = today.year
    current_month = today.month

    case parse_calver(current_version) do
      {:ok, ^current_year, ^current_month, patch} ->
        # Same month: increment patch
        "#{current_year}.#{current_month}.#{patch + 1}"

      _ ->
        # Different month or invalid: start fresh
        "#{current_year}.#{current_month}.0"
    end
  end

  defp parse_calver(version) do
    # Handle versions like "2025.12.5" or "2025.12.5-preview"
    case Regex.run(~r/^(\d{4})\.(\d{1,2})\.(\d+)/, version) do
      [_, year, month, patch] ->
        {:ok, String.to_integer(year), String.to_integer(month), String.to_integer(patch)}

      _ ->
        :error
    end
  end
end
