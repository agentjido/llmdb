{:ok, model, revision} =
  LLMDB.model(:openai, "gpt-6.2-sol", match: :exact, catalog: :base, with_revision: true)

IO.puts("#{model.provider}:#{model.id} #{revision.snapshot_id}")
