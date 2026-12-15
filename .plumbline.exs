[
  package_rules: true,
  inventory: [enabled: true, components: ["LLMDB"], usage_rules: true, load: true, bench: true],
  api: [enabled: true, required: ["LLMDB"]],
  examples: true,
  usage_rules: true,
  components: [enabled: true, required: ["LLMDB"]],
  obligations: true,
  performance: true
]
