# Using the Data

Look up a model or list the offers from a provider. Both operations read
the packaged CDB and locally installed model definitions.

```elixir
{:ok, model} = LLMDB.model("openai:gpt-6.2-sol")
openai_offers = LLMDB.models(:openai)
{:ok, provider} = LLMDB.provider(:openai)
```

Select models by capability and provider preference.

```elixir
LLMDB.candidates(require: [chat: true], prefer: [:anthropic, :openai])
LLMDB.capabilities(model)
```

Use an inline model for metadata that belongs to one request. Use the Mix
installer for a complete definition from LLMCatalog that the local catalog
does not yet contain. Use the archive package for full catalog reads.
See the [consumer integration guide](consumer-integration.md).
