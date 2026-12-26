defmodule LLMDBTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias LLMDB.Test.Index, as: Store

  setup do
    reset_test_state!()
    on_exit(&reset_test_state!/0)
    :ok
  end

  defp reset_test_state! do
    Store.clear!()

    Application.delete_env(:llm_db, :allow)
    Application.delete_env(:llm_db, :deny)
    Application.delete_env(:llm_db, :prefer)
    Application.delete_env(:llm_db, :filter)
  end

  # Load test data through the production filters and catalog writer
  defp load_with_test_data(config) when is_map(config) do
    # Extract test data
    providers = get_in(config, [:overrides, :providers]) || []
    models = get_in(config, [:overrides, :models]) || []

    # Set application env for filter (if provided as old format, convert)
    if Map.has_key?(config, :allow) or Map.has_key?(config, :deny) do
      Application.put_env(:llm_db, :filter, %{
        allow: Map.get(config, :allow, :all),
        deny: Map.get(config, :deny, %{})
      })
    end

    if Map.has_key?(config, :prefer), do: Application.put_env(:llm_db, :prefer, config.prefer)

    # Get config with test filters
    app_config = LLMDB.Config.get()

    # Compile filters (returns {filters, unknown: []})
    provider_ids = Enum.map(providers, & &1.id)

    {filters, _unknown_info} =
      LLMDB.Config.compile_filters(app_config.allow, app_config.deny, provider_ids)

    # Apply filters
    filtered_models = LLMDB.Engine.apply_filters(models, filters)

    # LLMDB.Test.Index builds the CDB with the production catalog writer.
    snapshot = %{
      providers: providers,
      models_by_key: Map.new(filtered_models, &{{&1.provider, &1.id}, &1})
    }

    # Store snapshot
    Store.put!(snapshot, [])
    {:ok, snapshot}
  end

  # Minimal test data for basic tests
  defp minimal_test_data do
    %{
      providers: [%{id: :test_provider, name: "Test Provider"}],
      models: [
        %{id: "test-model", provider: :test_provider, capabilities: %{chat: true}}
      ]
    }
  end

  # Two providers in unsorted order, an alias, and models that differ by capability.
  defp lookup_test_data do
    %{
      providers: [
        %{id: :zeta_provider, name: "Zeta Provider"},
        %{id: :test_provider, name: "Test Provider"}
      ],
      models: [
        %{
          id: "test-model",
          provider: :test_provider,
          aliases: ["tm-alias"],
          capabilities: %{chat: true, tools: %{enabled: true}}
        },
        %{id: "chat-model", provider: :test_provider, capabilities: %{chat: true}},
        %{
          id: "embed-model",
          provider: :test_provider,
          capabilities: %{chat: false, embeddings: true}
        },
        %{id: "zeta-model", provider: :zeta_provider, capabilities: %{chat: true}}
      ]
    }
  end

  describe "provider listing and lookup" do
    setup do
      {:ok, _} = load_with_test_data(%{overrides: lookup_test_data()})
      :ok
    end

    test "providers/0 returns every provider struct" do
      providers = LLMDB.providers()

      assert Enum.all?(providers, &is_struct(&1, LLMDB.Provider))
      assert Enum.sort(Enum.map(providers, & &1.id)) == [:test_provider, :zeta_provider]
    end

    test "provider/1 returns provider metadata" do
      assert {:ok, %LLMDB.Provider{id: :zeta_provider, name: "Zeta Provider"}} =
               LLMDB.provider(:zeta_provider)
    end

    test "provider/1 returns {:error, :not_found} for unknown provider" do
      assert {:error, :not_found} = LLMDB.provider(:nonexistent)
    end

    test "provider/1 accepts a provider name string without creating an atom" do
      assert {:ok, %LLMDB.Provider{id: :zeta_provider}} = LLMDB.provider("zeta_provider")
      assert {:error, :not_found} = LLMDB.provider("no_such_provider_486")
      assert_raise ArgumentError, fn -> String.to_existing_atom("no_such_provider_486") end
    end
  end

  describe "model listing and capability filters" do
    setup do
      {:ok, _} = load_with_test_data(%{overrides: lookup_test_data()})
      :ok
    end

    test "models/1 returns only the provider's model structs" do
      models = LLMDB.models(:test_provider)

      assert Enum.all?(models, &is_struct(&1, LLMDB.Model))

      assert Enum.sort(Enum.map(models, &{&1.provider, &1.id})) == [
               {:test_provider, "chat-model"},
               {:test_provider, "embed-model"},
               {:test_provider, "test-model"}
             ]
    end

    test "models/1 accepts a provider name string without creating an atom" do
      assert Enum.map(LLMDB.models("zeta_provider"), & &1.id) == ["zeta-model"]
      assert LLMDB.models("no_such_provider_486b") == []
      assert_raise ArgumentError, fn -> String.to_existing_atom("no_such_provider_486b") end
    end

    test "candidates/1 keeps models with required capabilities" do
      assert Enum.sort(LLMDB.candidates(scope: :test_provider, require: [chat: true])) == [
               {:test_provider, "chat-model"},
               {:test_provider, "test-model"}
             ]
    end

    test "candidates/1 drops models with forbidden capabilities" do
      assert Enum.sort(LLMDB.candidates(scope: :test_provider, forbid: [embeddings: true])) == [
               {:test_provider, "chat-model"},
               {:test_provider, "test-model"}
             ]
    end

    test "candidates/1 combines required nested capabilities with forbidden ones" do
      assert LLMDB.candidates(
               scope: :test_provider,
               require: [chat: true, tools: true],
               forbid: [embeddings: true]
             ) == [{:test_provider, "test-model"}]
    end
  end

  describe "model lookup" do
    setup do
      {:ok, _} = load_with_test_data(%{overrides: lookup_test_data()})
      :ok
    end

    test "model/2 returns model by provider and id" do
      assert {:ok, %LLMDB.Model{provider: :test_provider, id: "chat-model"}} =
               LLMDB.model(:test_provider, "chat-model")
    end

    test "model/2 resolves aliases" do
      assert {:ok, %LLMDB.Model{provider: :test_provider, id: "test-model"}} =
               LLMDB.model(:test_provider, "tm-alias")
    end

    test "model/2 returns :not_found for a missing model of a known provider" do
      assert {:error, :not_found} = LLMDB.model(:test_provider, "missing")

      assert {:error, {:not_found, :test_provider, "missing"}} =
               LLMDB.model("test_provider:missing", request: true)
    end

    test "model/3 accepts request: true like model/2" do
      assert {:ok, %LLMDB.Model{id: "test-model"} = row} =
               LLMDB.model(:test_provider, "tm-alias", request: true)

      assert {:ok, ^row} = LLMDB.model({:test_provider, "tm-alias"}, request: true)

      assert {:error, {:not_found, :test_provider, "missing"}} =
               LLMDB.model(:test_provider, "missing", request: true)

      assert {:ok, %LLMDB.Model{id: "test-model"}} =
               LLMDB.model(:test_provider, "test-model", match: :exact)

      assert_raise ArgumentError, fn -> LLMDB.model(:test_provider, "test-model", []) end
    end

    test "model/1,2,3 return :unknown_provider for an unknown provider in every spec form" do
      log =
        capture_log(fn ->
          for result <- [
                LLMDB.model({:openai, "nonexistent-model"}),
                LLMDB.model(:openai, "nonexistent-model"),
                LLMDB.model({:openai, "nonexistent-model"}, request: true),
                LLMDB.model(:openai, "nonexistent-model", request: true),
                LLMDB.model(:openai, "nonexistent-model", match: :exact),
                LLMDB.model(:openai, "nonexistent-model", match: :exact, catalog: :base)
              ] do
            assert result == {:error, :unknown_provider}
          end
        end)

      assert log =~ "Earlier releases returned {:error, :not_found}"

      assert log =~
               ~s(Earlier releases returned {:error, {:not_found, :openai, "nonexistent-model"}})

      assert capture_log(fn ->
               for result <- [
                     LLMDB.model("openai:nonexistent-model"),
                     LLMDB.model({"openai", "nonexistent-model"}),
                     LLMDB.model("openai:nonexistent-model", request: true)
                   ] do
                 assert result == {:error, :unknown_provider}
               end

               refute LLMDB.allowed?({:openai, "nonexistent-model"})
               assert LLMDB.capabilities({:openai, "nonexistent-model"}) == nil
             end) == ""
    end
  end

  describe "capabilities/1" do
    setup do
      {:ok, _} = load_with_test_data(%{overrides: lookup_test_data()})
      :ok
    end

    test "capabilities/1 with tuple spec returns the model's capabilities" do
      assert %{chat: false, embeddings: true} =
               LLMDB.capabilities({:test_provider, "embed-model"})
    end

    test "capabilities/1 with string spec returns the model's capabilities" do
      assert %{chat: true, tools: %{enabled: true}} =
               LLMDB.capabilities("test_provider:test-model")
    end

    test "capabilities/1 returns nil for unknown model" do
      assert LLMDB.capabilities({:openai, "nonexistent"}) == nil
    end
  end

  describe "allowed?/1" do
    test "allowed?/1 returns false for a malformed spec instead of raising" do
      {:ok, _} = load_with_test_data(%{overrides: minimal_test_data()})

      assert LLMDB.allowed?({:test_provider, "test-model"})
      refute LLMDB.allowed?({:test_provider, :test_model})
      refute LLMDB.allowed?({:test_provider, "test-model", "extra"})
      refute LLMDB.allowed?(:test_provider)
    end

    test "allowed?/1 returns true for allowed model with :all filter" do
      config = %{
        overrides: %{
          providers: [%{id: :test_provider}],
          models: [
            %{id: "test-model", provider: :test_provider, capabilities: %{chat: true}}
          ]
        },
        allow: :all,
        deny: %{},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      assert LLMDB.allowed?({:test_provider, "test-model"}) == true
    end

    test "allowed?/1 returns false for denied model" do
      config = %{
        overrides: %{
          providers: [%{id: :test_provider}],
          models: [
            %{id: "test-model", provider: :test_provider, capabilities: %{chat: true}},
            %{id: "other-model", provider: :test_provider, capabilities: %{chat: true}}
          ]
        },
        allow: :all,
        deny: %{test_provider: ["test-model"]},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      assert LLMDB.allowed?({:test_provider, "test-model"}) == false
      assert LLMDB.allowed?({:test_provider, "other-model"}) == true
    end

    test "allowed?/1 with string spec" do
      config = %{
        overrides: %{
          providers: [%{id: :test_provider}],
          models: [
            %{id: "test-model", provider: :test_provider, capabilities: %{chat: true}}
          ]
        },
        allow: :all,
        deny: %{},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      assert LLMDB.allowed?("test_provider:test-model") == true
    end
  end

  describe "select/1" do
    test "select/1 returns first matching model" do
      config = %{
        overrides: %{
          providers: [%{id: :provider_a}, %{id: :provider_b}],
          models: [
            %{
              id: "model-a1",
              provider: :provider_a,
              capabilities: %{chat: true, tools: %{enabled: true}}
            },
            %{
              id: "model-b1",
              provider: :provider_b,
              capabilities: %{chat: true, tools: %{enabled: true}}
            }
          ]
        },
        allow: %{provider_a: ["*"], provider_b: ["*"]},
        deny: %{openai: ["*"], anthropic: ["*"]},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      {:ok, {provider, model_id}} = LLMDB.select(require: [chat: true, tools: true])

      assert provider in [:provider_a, :provider_b]
      assert is_binary(model_id)
    end

    test "select/1 respects prefer order" do
      config = %{
        overrides: %{
          providers: [%{id: :provider_a}, %{id: :provider_b}],
          models: [
            %{
              id: "model-a1",
              provider: :provider_a,
              capabilities: %{chat: true, tools: %{enabled: true}}
            },
            %{
              id: "model-b1",
              provider: :provider_b,
              capabilities: %{chat: true, tools: %{enabled: true}}
            }
          ]
        },
        allow: :all,
        deny: %{},
        prefer: [:provider_b, :provider_a]
      }

      {:ok, _} = load_with_test_data(config)

      {:ok, {provider, model_id}} =
        LLMDB.select(require: [chat: true, tools: true], prefer: [:provider_b, :provider_a])

      assert provider == :provider_b
      assert model_id == "model-b1"
    end

    test "select/1 with scope restricts to single provider" do
      config = %{
        overrides: %{
          providers: [%{id: :provider_a}, %{id: :provider_b}],
          models: [
            %{
              id: "model-a1",
              provider: :provider_a,
              capabilities: %{chat: true}
            },
            %{
              id: "model-b1",
              provider: :provider_b,
              capabilities: %{chat: true}
            }
          ]
        },
        allow: :all,
        deny: %{},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      {:ok, {provider, model_id}} = LLMDB.select(require: [chat: true], scope: :provider_a)

      assert provider == :provider_a
      assert model_id == "model-a1"
    end

    test "select/1 respects forbid filter" do
      config = %{
        overrides: %{
          providers: [%{id: :provider_a}],
          models: [
            %{
              id: "model-a1",
              provider: :provider_a,
              capabilities: %{chat: true, embeddings: true}
            },
            %{
              id: "model-a2",
              provider: :provider_a,
              capabilities: %{chat: true, embeddings: false}
            }
          ]
        },
        allow: %{provider_a: ["*"]},
        deny: %{openai: ["*"], anthropic: ["*"]},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      {:ok, {provider, model_id}} =
        LLMDB.select(require: [chat: true], forbid: [embeddings: true])

      assert provider == :provider_a
      assert model_id == "model-a2"
    end

    test "select/1 returns :no_match when no models match" do
      config = %{
        overrides: %{
          providers: [%{id: :provider_a}],
          models: [
            %{
              id: "model-a1",
              provider: :provider_a,
              capabilities: %{chat: true, tools: %{enabled: false}}
            }
          ]
        },
        allow: %{provider_a: ["*"]},
        deny: %{openai: ["*"], anthropic: ["*"]},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      assert {:error, :no_match} = LLMDB.select(require: [tools: true])
    end
  end

  describe "spec formatting" do
    test "build/2 and format/2 accept the parse/2 format names" do
      assert LLMDB.build({:openai, "gpt-4o"}, format: :colon) == "openai:gpt-4o"
      assert LLMDB.build("openai:gpt-4o", format: :at) == "gpt-4o@openai"
      assert LLMDB.format({:openai, "gpt-4o"}, :at) == "gpt-4o@openai"
      assert LLMDB.build({:openai, "gpt-4o"}, format: :provider_colon_model) == "openai:gpt-4o"
      assert_raise ArgumentError, fn -> LLMDB.build({:openai, "gpt-4o"}, format: :dash) end
    end
  end

  describe "spec parsing" do
    setup do
      {:ok, _} = load_with_test_data(%{overrides: minimal_test_data()})
      :ok
    end

    test "model/1 parses provider:model format" do
      providers = LLMDB.providers()

      if providers != [] do
        provider_id = hd(providers).id
        models = LLMDB.models(provider_id)

        if models != [] do
          model_data = hd(models)
          spec = "#{provider_id}:#{model_data.id}"

          assert {:ok, fetched} = LLMDB.model(spec)
          assert is_struct(fetched, LLMDB.Model)
          assert fetched.id == model_data.id
          assert fetched.provider == provider_id
        end
      end
    end

    test "model/1 returns error for invalid format" do
      assert {:error, :invalid_format} = LLMDB.model("no-colon")
    end

    test "model/1 returns error for unknown provider" do
      assert {:error, :unknown_provider} = LLMDB.model("nonexistent:model")
    end

    test "model/1 prefers a regional Bedrock entry over the base model" do
      Store.clear!()

      {:ok, _} =
        load_with_test_data(%{
          overrides: %{
            providers: [%{id: :amazon_bedrock, name: "Amazon Bedrock"}],
            models: [
              %{
                id: "anthropic.claude-sonnet-4-5-20250929-v1:0",
                provider: :amazon_bedrock,
                capabilities: %{chat: true},
                cost: %{input: 3, output: 15}
              },
              %{
                id: "eu.anthropic.claude-sonnet-4-5-20250929-v1:0",
                provider: :amazon_bedrock,
                capabilities: %{chat: true},
                cost: %{input: 3.3, output: 16.5}
              }
            ]
          }
        })

      assert {:ok, model} =
               LLMDB.model("amazon_bedrock:eu.anthropic.claude-sonnet-4-5-20250929-v1:0")

      assert model.id == "eu.anthropic.claude-sonnet-4-5-20250929-v1:0"
      assert model.cost.input == 3.3

      assert {:ok, model} =
               LLMDB.model("amazon_bedrock:us.anthropic.claude-sonnet-4-5-20250929-v1:0")

      assert model.id == "anthropic.claude-sonnet-4-5-20250929-v1:0"
      assert model.cost.input == 3
    end

    test "model/1 strips Bedrock inference profile prefixes without a regional entry" do
      Store.clear!()

      {:ok, _} =
        load_with_test_data(%{
          overrides: %{
            providers: [%{id: :amazon_bedrock, name: "Amazon Bedrock"}],
            models: [
              %{
                id: "anthropic.claude-sonnet-4-5-20250929-v1:0",
                provider: :amazon_bedrock,
                capabilities: %{chat: true}
              }
            ]
          }
        })

      # Without prefix
      assert {:ok, model} =
               LLMDB.model("amazon_bedrock:anthropic.claude-sonnet-4-5-20250929-v1:0")

      assert model.id == "anthropic.claude-sonnet-4-5-20250929-v1:0"

      # With au. prefix
      assert {:ok, model} =
               LLMDB.model("amazon_bedrock:au.anthropic.claude-sonnet-4-5-20250929-v1:0")

      assert model.id == "anthropic.claude-sonnet-4-5-20250929-v1:0"

      # With us. prefix
      assert {:ok, model} =
               LLMDB.model("amazon_bedrock:us.anthropic.claude-sonnet-4-5-20250929-v1:0")

      assert model.id == "anthropic.claude-sonnet-4-5-20250929-v1:0"

      # With eu. prefix
      assert {:ok, model} =
               LLMDB.model("amazon_bedrock:eu.anthropic.claude-sonnet-4-5-20250929-v1:0")

      assert model.id == "anthropic.claude-sonnet-4-5-20250929-v1:0"
    end

    test "model/2 resolves model by provider and id" do
      providers = LLMDB.providers()

      if providers != [] do
        provider_id = hd(providers).id
        models = LLMDB.models(provider_id)

        if models != [] do
          model_data = hd(models)

          assert {:ok, resolved_model} = LLMDB.model(provider_id, model_data.id)
          assert resolved_model.id == model_data.id
          assert resolved_model.provider == provider_id
        end
      end
    end

    test "model/2 returns error for unknown model" do
      [%{id: provider_id} | _] = LLMDB.providers()
      assert {:error, :not_found} = LLMDB.model(provider_id, "nonexistent")
    end

    test "model/1 with string spec resolves model" do
      providers = LLMDB.providers()

      if providers != [] do
        provider_id = hd(providers).id
        models = LLMDB.models(provider_id)

        if models != [] do
          model_data = hd(models)
          spec = "#{provider_id}:#{model_data.id}"

          assert {:ok, resolved_model} = LLMDB.model(spec)
          assert resolved_model.id == model_data.id
          assert resolved_model.provider == provider_id
        end
      end
    end
  end

  describe "capability predicates" do
    test "matches chat capability" do
      config = %{
        overrides: %{
          providers: [%{id: :test_provider}],
          models: [
            %{id: "chat-model", provider: :test_provider, capabilities: %{chat: true}},
            %{id: "no-chat-model", provider: :test_provider, capabilities: %{chat: false}}
          ]
        },
        allow: :all,
        deny: %{},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      models =
        LLMDB.models(:test_provider)
        |> Enum.filter(fn m -> m.capabilities.chat == true end)

      assert length(models) == 1
      assert hd(models).id == "chat-model"
    end

    test "matches nested tool capabilities" do
      config = %{
        overrides: %{
          providers: [%{id: :test_provider}],
          models: [
            %{
              id: "tools-model",
              provider: :test_provider,
              capabilities: %{tools: %{enabled: true, streaming: true}}
            },
            %{
              id: "no-tools-model",
              provider: :test_provider,
              capabilities: %{tools: %{enabled: false}}
            }
          ]
        },
        allow: :all,
        deny: %{},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      models =
        LLMDB.models(:test_provider)
        |> Enum.filter(fn m -> get_in(m.capabilities, [:tools, :enabled]) == true end)

      assert length(models) == 1
      assert hd(models).id == "tools-model"

      models =
        LLMDB.models(:test_provider)
        |> Enum.filter(fn m ->
          get_in(m.capabilities, [:tools, :enabled]) == true and
            get_in(m.capabilities, [:tools, :streaming]) == true
        end)

      assert length(models) == 1
      assert hd(models).id == "tools-model"
    end

    test "matches nested json capabilities" do
      config = %{
        overrides: %{
          providers: [%{id: :test_provider}],
          models: [
            %{
              id: "json-model",
              provider: :test_provider,
              capabilities: %{json: %{native: true, schema: true}}
            },
            %{
              id: "no-json-model",
              provider: :test_provider,
              capabilities: %{json: %{native: false}}
            }
          ]
        },
        allow: :all,
        deny: %{},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      models =
        LLMDB.models(:test_provider)
        |> Enum.filter(fn m -> get_in(m.capabilities, [:json, :native]) == true end)

      assert length(models) == 1
      assert hd(models).id == "json-model"

      models =
        LLMDB.models(:test_provider)
        |> Enum.filter(fn m ->
          get_in(m.capabilities, [:json, :native]) == true and
            get_in(m.capabilities, [:json, :schema]) == true
        end)

      assert length(models) == 1
      assert hd(models).id == "json-model"
    end

    test "matches nested streaming capabilities" do
      config = %{
        overrides: %{
          providers: [%{id: :test_provider}],
          models: [
            %{
              id: "streaming-model",
              provider: :test_provider,
              capabilities: %{streaming: %{text: true, tool_calls: true}}
            },
            %{
              id: "no-streaming-model",
              provider: :test_provider,
              capabilities: %{streaming: %{text: false, tool_calls: false}}
            }
          ]
        },
        allow: :all,
        deny: %{},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      models =
        LLMDB.models(:test_provider)
        |> Enum.filter(fn m -> get_in(m.capabilities, [:streaming, :tool_calls]) == true end)

      assert length(models) == 1
      assert hd(models).id == "streaming-model"
    end
  end

  describe "integration tests" do
    test "filters work with deny patterns" do
      config = %{
        overrides: %{
          providers: [%{id: :test_provider}],
          models: [
            %{id: "allowed-model", provider: :test_provider, capabilities: %{chat: true}},
            %{id: "denied-model", provider: :test_provider, capabilities: %{chat: true}}
          ]
        },
        allow: %{test_provider: ["*"]},
        deny: %{test_provider: ["denied-model"], openai: ["*"], anthropic: ["*"]},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      assert LLMDB.allowed?({:test_provider, "allowed-model"}) == true
      assert LLMDB.allowed?({:test_provider, "denied-model"}) == false

      {:ok, {provider, model_id}} = LLMDB.select(require: [chat: true])
      assert provider == :test_provider
      assert model_id == "allowed-model"
    end
  end

  describe "error cases" do
    test "handles missing capabilities gracefully" do
      config = %{
        overrides: %{
          providers: [%{id: :test_provider}],
          models: [
            %{id: "minimal-model", provider: :test_provider}
          ]
        },
        allow: :all,
        deny: %{},
        prefer: []
      }

      {:ok, _} = load_with_test_data(config)

      models =
        LLMDB.models(:test_provider)
        |> Enum.filter(fn m -> get_in(m.capabilities, [:chat]) == true end)

      assert models == []
    end

    test "handles invalid spec format" do
      {:ok, _} = load_with_test_data(%{overrides: minimal_test_data()})

      assert {:error, :invalid_format} = LLMDB.model("invalid")
    end
  end

  describe "packaged catalog regressions" do
    test "model/1 resolves ElevenLabs TTS models by string spec" do
      assert {:ok, model} = LLMDB.model("elevenlabs:eleven_multilingual_v2")

      assert model.provider == :elevenlabs
      assert model.id == "eleven_multilingual_v2"
      assert model.modalities.input == [:text]
      assert model.modalities.output == [:audio]
      assert model.capabilities.chat == false
      assert model.capabilities.embeddings == false
      assert model.extra["api"] == "tts"
    end
  end
end
