defmodule LLMDB.History.LineageTest do
  use ExUnit.Case, async: true

  alias LLMDB.History.Lineage

  @tag :tmp_dir
  test "both override formats preserve the original key through successive renames", %{
    tmp_dir: dir
  } do
    path = Path.join(dir, "lineage_overrides.json")
    overrides = %{"p:new" => "p:middle", "p:middle" => "p:old"}

    for value <- [overrides, %{"lineage" => overrides}] do
      File.write!(path, Jason.encode!(value))
      assert {:ok, ^overrides} = Lineage.load_overrides(dir)
      assert %{"p:new" => "p:old"} = Lineage.initialize(%{"p:new" => %{}}, overrides)

      assert %{"p:new" => "p:original"} =
               Lineage.resolve(
                 %{"p:old" => %{}},
                 %{"p:new" => %{}},
                 %{"p:old" => "p:original"},
                 overrides
               )
    end
  end

  @tag :tmp_dir
  test "invalid override files identify their path without accepting a partial mapping", %{
    tmp_dir: dir
  } do
    path = Path.join(dir, "lineage_overrides.json")

    for invalid <- ["{", "[]", ~s({"p:one":"p:old","p:two":42})] do
      File.write!(path, invalid)
      assert {:error, message} = Lineage.load_overrides(dir)
      assert message =~ path
    end
  end

  test "removals and updates keep their previous lineage if a current row is missing" do
    events = [%{type: "removed", model_key: "p:old"}, %{type: "updated", model_key: "p:other"}]
    previous = %{"p:old" => "p:original", "p:other" => "p:first"}

    assert [%{lineage_key: "p:original"}, %{lineage_key: "p:first"}] =
             Lineage.attach(events, previous, %{})
  end

  test "an explicit lineage wins over a plausible rename and cycles terminate" do
    old = %{"p:a" => %{"id" => "a", "provider" => "p", "name" => "Shared", "model" => "x"}}

    new = %{
      "p:b" => %{
        "id" => "b",
        "provider" => "p",
        "name" => "Shared",
        "model" => "x",
        "aliases" => ["a"]
      }
    }

    assert %{"p:b" => "p:a"} = Lineage.resolve(old, new, %{}, %{})
    assert %{"p:b" => "p:other"} = Lineage.resolve(old, new, %{}, %{"p:b" => "p:other"})
    assert %{"p:a" => "p:a"} = Lineage.initialize(old, %{"p:a" => "p:b", "p:b" => "p:a"})
  end
end
