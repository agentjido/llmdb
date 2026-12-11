# LLM API contract fixture

These 23 records come from the public LLM API cache in LLMDB commit
`77b3fcf50e2df410dd3ee61e682982616d3ee14d`. The cache source is
`https://api.llmapi.ai/v1/models`. The fixture keeps the fields the adapter
reads. Model availability and pricing can change.

The model contract tests build a temporary snapshot from these records with
the same source adapter, local provider metadata, snapshot builder, and runtime
loader used for the packaged catalog. The current-cache tests still check that
the packaged snapshot agrees with the current source cache.
