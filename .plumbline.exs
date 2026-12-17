Code.require_file("maintainer/checks/catalog.exs", __DIR__)

[
  plugins: [LLMDB.Checks.Catalog],
  package_rules: true,
  inventory: [
    enabled: true,
    components: ["LLMDB"],
    covenants: ["LLMDB"],
    usage_rules: true,
    load: true,
    bench: true
  ],
  api: [enabled: true, required: ["LLMDB", "LLMDB.Model", "LLMDB.Provider", "LLMDB.Pricing"]],
  examples: true,
  usage_rules: true,
  components: [enabled: true, required: ["LLMDB"]],
  obligations: [
    enabled: true,
    required: ["llmdb.lookup.I1", "llmdb.revision.I1", "llmdb.selection.I1"]
  ],
  performance: true
]
