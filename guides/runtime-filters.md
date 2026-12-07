# Select and Filter Models

Pass capability filters and provider preferences to each query.

```elixir
LLMDB.candidates(
  require: [chat: true, tools: true],
  forbid: [reasoning: true],
  prefer: [:openai, :anthropic]
)
```

To apply an application policy, filter these results by provider and ID before
they go to a model selector. Use `LLMDB.model/1` for an exact offer or alias.
