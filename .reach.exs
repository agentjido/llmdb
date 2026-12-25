[
  checks: [source_paths: ["lib", "maintainer"]],
  layers: [
    api: ["LLMDB", "LLMDB.Application"],
    lookup: [
      "LLMDB.CDB",
      "LLMDB.PackagedLookup",
      "LLMDB.ModelResolver",
      "LLMDB.Store",
      "LLMDB.ReqLLMCompat.*",
      "LLMDB.Runtime.*"
    ],
    data: [
      "LLMDB.Model",
      "LLMDB.ModelJSON",
      "LLMDB.Provider",
      "LLMDB.Pricing",
      "LLMDB.Schema",
      "LLMDB.Schema.*"
    ],
    tooling: [
      "LLMDB.Build.*",
      "LLMDB.Engine",
      "LLMDB.Engine.*",
      "LLMDB.History",
      "LLMDB.History.*",
      "LLMDB.Maintenance.*",
      "LLMDB.Snapshot",
      "LLMDB.Snapshot.*",
      "LLMDB.Source",
      "LLMDB.Sources.*"
    ]
  ],
  deps: [
    forbidden: [
      {:api, :tooling},
      {:lookup, :tooling},
      {:data, :tooling}
    ]
  ]
]
