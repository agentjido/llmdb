defmodule LLMDB.ModelAliasesTest do
  use ExUnit.Case, async: false

  setup do
    original = Application.fetch_env(:llm_db, :model_aliases)
    catalog = LLMDB.Store.get()

    on_exit(fn ->
      case original do
        {:ok, value} -> Application.put_env(:llm_db, :model_aliases, value)
        :error -> Application.delete_env(:llm_db, :model_aliases)
      end

      case catalog do
        %{snapshot: snapshot, opts: opts} -> LLMDB.Store.put!(snapshot, opts)
        nil -> LLMDB.Store.clear!()
      end
    end)

    assert {:ok, _} = LLMDB.load()
    :ok
  end

  test "a local alias uses the configured provider and the target metadata" do
    Application.put_env(:llm_db, :model_aliases, %{"fast" => "openai:gpt-6.1-terra"})

    assert {:ok, {:openai, "gpt-6.1-terra"}} = LLMDB.parse("model:fast")
    assert {:ok, target} = LLMDB.model("openai:gpt-6.1-terra")
    assert {:ok, ^target} = LLMDB.model("model:fast")
    assert LLMDB.allowed?("model:fast")
    assert {:ok, {:openai, "gpt-6.1-terra", ^target}} = LLMDB.Spec.resolve("model:fast")

    Application.put_env(:llm_db, :model_aliases, %{"fast" => "claude-haiku-4-5@anthropic"})

    assert {:ok, %LLMDB.Model{provider: :anthropic, id: "claude-haiku-4-5-20251001"}} =
             LLMDB.model("model:fast")
  end

  test "missing aliases and invalid targets return explicit errors" do
    Application.delete_env(:llm_db, :model_aliases)
    assert {:error, {:unknown_model_alias, "fast"}} = LLMDB.model("model:fast")

    Application.put_env(:llm_db, :model_aliases, %{
      "fast" => "model:fast",
      "malformed" => "gpt-6.1-terra",
      "missing" => "openai:missing-alias-target"
    })

    assert {:error, {:invalid_model_alias, "fast", :unknown_provider}} =
             LLMDB.model("model:fast")

    assert {:error, {:invalid_model_alias, "malformed", :invalid_format}} =
             LLMDB.model("model:malformed")

    assert {:error, :not_found} = LLMDB.model("model:missing")
  end

  test "the filename-safe format still accepts model IDs that start with model:" do
    assert {:ok, {:openai, "model:fast"}} = LLMDB.parse("model:fast@openai")
  end
end
