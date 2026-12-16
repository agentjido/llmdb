[
  # Runtime API
  %Plumbline.Standard.Requirement{
    id: "llmdb.lookup.I2",
    boundary: "LLMDB.model/3",
    must: "Exact lookup returns the row whose provider and canonical ID match the input.",
    cases: %{
      "alias_only" =>
        "Ordinary lookup resolves short to vendor/model:stable. Exact lookup accepts the full ID and returns :not_found for short.",
      "regional_collision" =>
        "An exact Bedrock lookup returns the regional row when its ID is also an alias of the base row."
    }
  },
  %Plumbline.Standard.Requirement{
    id: "llmdb.revision.I2",
    boundary: "LLMDB.model/3",
    must: "Return the source revision of the matching bundled row when requested.",
    cases: %{
      "base_after_filter" =>
        "A filter hides the row from loaded lookup. Base lookup still returns the same row and revision.",
      "missing_row" =>
        "A missing base row returns {:error, :not_found} even when the caller requests a revision."
    }
  },
  %Plumbline.Standard.Requirement{
    id: "llmdb.selection.I2",
    boundary: "LLMDB.select/1",
    must:
      "Select the first visible candidate that meets the query, or return {:error, :no_match}.",
    cases: %{
      "preferred_chat" =>
        "Only chat models qualify. The preferred provider comes first in candidates and wins selection.",
      "denied_chat" =>
        "Denying the only scoped chat model hides its alias and leaves no match, even if an embedding model remains."
    }
  },
  %Plumbline.Standard.Requirement{
    id: "llmdb.pricing.I1",
    boundary: "LLMDB.Pricing.resolve/2",
    must: "Apply a batch discount once and require enough context to determine the price.",
    cases: %{
      "batch" => "A 50% discount reduces USD 4 to USD 2 per million input tokens.",
      "sync" => "A synchronous request pays USD 4 per million input tokens without a modifier.",
      "unknown_api" => "If the API is unknown, return a missing_context error for api."
    }
  },

  # Catalog build
  %Plumbline.Standard.Requirement{
    id: "llmdb.experimental.I1",
    boundary: "LLMDB.Build.Normalize.normalize_models/1",
    must: "Keep the :experimental key and convert only the keys inside it to strings.",
    cases: %{
      "nested_list" => "Keys in list entries become strings. Sibling metadata stays intact."
    }
  },
  %Plumbline.Standard.Requirement{
    id: "llmdb.flex.I1",
    boundary: "LLMDB.Enrich.Flex.enrich_models/2",
    must: "Apply the provider's versioned Flex policy to the selected model.",
    cases: %{
      "versioned_policy" => "Keep the region and add the model version under Flex constraints."
    }
  },
  %Plumbline.Standard.Requirement{
    id: "llmdb.hosted_reasoning.I1",
    boundary: "LLMDB.Maintenance.Enrich.enrich_models/1",
    must:
      "Bedrock models with reasoning enabled inherit missing reasoning data from native Claude.",
    cases: %{
      "map" => "A map inherits thinking types, effort levels and thinking constraints.",
      "validated_model" => "A validated LLMDB.Model inherits the same data and stays a struct."
    }
  }
]
