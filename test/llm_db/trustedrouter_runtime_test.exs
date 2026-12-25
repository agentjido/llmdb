defmodule LLMDB.TrustedRouterRuntimeTest do
  use ExUnit.Case, async: true

  alias LLMDB.Enrich.RuntimeContract
  alias LLMDB.Provider
  alias LLMDB.Sources.Local

  test "declares TrustedRouter's OpenAI chat compatible runtime contract" do
    {:ok, providers} = Local.load(%{dir: "priv/llm_db/local"})

    provider =
      providers
      |> Map.fetch!("trustedrouter")
      |> Map.delete(:models)
      |> Map.put(:id, :trustedrouter)
      |> Provider.new!()
      |> RuntimeContract.enrich_provider()

    refute provider.catalog_only
    assert provider.runtime.base_url == "https://api.trustedrouter.com/v1"
    assert provider.runtime.default_headers == %{"X-Title": "LLM DB"}
    assert provider.runtime.auth.type == "bearer"
    assert provider.runtime.auth.env == ["TRUSTEDROUTER_API_KEY"]
    assert provider.runtime.doc_url == "https://trustedrouter.com/docs?utm_source=llm-db"
  end
end
