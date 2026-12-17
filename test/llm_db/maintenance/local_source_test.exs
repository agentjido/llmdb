defmodule LLMDB.Maintenance.LocalSourceTest do
  use ExUnit.Case, async: true

  alias LLMDB.Maintenance.LocalSource

  @moduletag :tmp_dir

  test "strict loading rejects a damaged override while a preview retains valid siblings", %{
    tmp_dir: dir
  } do
    provider = Path.join(dir, "openai")
    File.mkdir_p!(provider)
    File.write!(Path.join(provider, "one.toml"), ~s(id = "one"))
    bad = Path.join(provider, "broken.toml")
    File.write!(bad, "id = [")
    assert {:error, {:invalid_local_input, ^bad, reason}} = LocalSource.load_strict(%{dir: dir})
    assert is_binary(reason)

    assert {:ok, %{"openai" => %{models: [%{id: "one", provider: :openai}]}}} =
             LocalSource.load(%{dir: dir})
  end

  test "a directory read error identifies the failed provider or the failed root", %{tmp_dir: dir} do
    provider = Path.join(dir, "openai")
    File.mkdir_p!(provider)

    reader = fn
      ^dir -> ["openai"]
      ^provider -> raise "provider unavailable"
    end

    opts = %{dir: dir, dir_reader: reader}

    assert {:error, {:invalid_local_input, ^provider, "provider unavailable"}} =
             LocalSource.load_strict(opts)

    assert {:ok, %{}} = LocalSource.load(opts)

    assert {:error, {:scan_failed, %RuntimeError{message: "root unavailable"}}} =
             LocalSource.load_strict(%{
               dir: dir,
               dir_reader: fn _ -> raise "root unavailable" end
             })
  end
end
