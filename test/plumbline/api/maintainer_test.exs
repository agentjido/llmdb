defmodule Plumbline.Api.MaintainerTest do
  use Plumbline.APICase, async: true

  public_api LLMDB.Archive do
    @spec decode(binary()) ::
            {:error, term()}
            | {:ok,
               %{
                 providers: [map()],
                 models: [map()],
                 generated_at: String.t() | nil,
                 snapshot_id: String.t() | nil
               }}
  end

  public_api LLMDB.Config do
    @function compile_filters: 2
    @spec compile_filters(allow :: :all | map(), deny :: map(), known_providers :: [atom()] | nil) ::
            {%{allow: :all | :none | map(), deny: map()}, unknown: [term()]}
    @spec get() :: map()
  end

  public_api LLMDB.Engine do
    @function run: 0
    @spec apply_filters([map()], map()) :: [map()]
    @spec build_nested_providers([map()], [map()]) :: %{required(atom()) => map()}
    @spec run(keyword()) :: {:error, term()} | {:ok, map()}
  end

  public_api LLMDB.Enrich.AzureWireProtocol do
    @spec build_lookup() :: %{required(String.t()) => atom()}
    @spec enrich_models([map()]) :: [map()]
  end

  public_api LLMDB.ExecutionContract do
    @spec enrich([LLMDB.Provider.t()], [LLMDB.Model.t()]) ::
            {[LLMDB.Provider.t()], [LLMDB.Model.t()]}
    @spec enrich_model(LLMDB.Model.t(), LLMDB.Provider.t() | nil) :: LLMDB.Model.t()
    @spec enrich_provider(LLMDB.Provider.t()) :: LLMDB.Provider.t()
  end

  public_api LLMDB.History do
    @spec available?() :: boolean()
    @spec meta() :: {:error, :history_unavailable | term()} | {:ok, map()}
    @spec recent(pos_integer()) :: {:error, term()} | {:ok, [event()]}
    @spec recent_with_meta(pos_integer()) :: {:error, term()} | {:ok, [event()], map()}
    @spec timeline(String.t() | atom(), String.t()) :: {:error, term()} | {:ok, [event()]}
    @spec timeline_with_meta(String.t() | atom(), String.t()) ::
            {:error, term()} | {:ok, [event()], map()}
    @type event() :: map()
  end

  public_api LLMDB.History.Bundle do
    @function history_dir: 0
    @function install_archive: 1
    @function read_meta: 0
    @spec history_dir(String.t() | nil) :: String.t()
    @spec install_archive(String.t(), String.t() | nil) :: :ok | {:error, term()}
    @spec read_meta(String.t() | nil) :: {:error, term()} | {:ok, map()}
  end

  public_api LLMDB.History.Migrator do
    @function run: 0
    @spec run(keyword()) :: {:error, term()} | {:ok, summary()}
    @type summary() :: %{
            commits_scanned: non_neg_integer(),
            commits_processed: non_neg_integer(),
            snapshots_written: non_neg_integer(),
            unique_snapshots_written: non_neg_integer(),
            events_written: non_neg_integer(),
            output_dir: String.t(),
            snapshots_dir: String.t(),
            snapshot_index_path: String.t(),
            latest_path: String.t(),
            from_snapshot_id: String.t() | nil,
            to_snapshot_id: String.t() | nil
          }
  end

  public_api LLMDB.Loader do
    @function load: 0
    @spec compute_digest(list(), list(), map()) :: String.t()
    @spec load(keyword()) :: {:error, term()} | {:ok, map()}
    @spec snapshot_items(map()) ::
            {:error, term()}
            | {:ok, {[LLMDB.Provider.t()], [LLMDB.Model.t()], String.t() | nil, String.t() | nil}}
  end

  public_api LLMDB.Merge do
    @function merge_list_by_id: 2
    @function resolver: 0
    @spec compile_excludes(map()) :: map()
    @spec compile_pattern(String.t()) :: Regex.t()
    @spec deep_merge(any(), any(), resolver3()) :: any()
    @spec matches_exclude?(String.t() | nil, [Regex.t() | String.t()]) :: boolean()
    @spec merge(map(), map(), :higher | :lower) :: map()
    @spec merge_list_by_id([map()], [map()], String.t() | atom()) :: [map()]
    @spec merge_models([map()], [map()], map()) :: [map()]
    @spec merge_providers([map()], [map()]) :: [map()]
    @spec resolver(keyword()) :: resolver3()
    @type continue_deep_merge() :: {module(), :continue_deep_merge}
    @type resolver3() :: (any(), any(), any() -> any())
  end

  public_api LLMDB.Runtime do
    @function compile: 0
    @spec compile(keyword()) :: map()
  end

  public_api LLMDB.Snapshot do
    @function decode: 1
    @function from_engine_snapshot: 1
    @function metadata: 1
    @function read: 1
    @spec build_dir() :: String.t()
    @spec build_meta_path() :: String.t()
    @spec build_path() :: String.t()
    @spec counts(map()) :: %{provider_count: non_neg_integer(), model_count: non_neg_integer()}
    @spec decode(binary(), keyword()) :: {:error, term()} | {:ok, map()}
    @spec encode(map()) :: String.t()
    @spec from_engine_snapshot(map(), keyword()) :: map()
    @spec history_archive_filename() :: String.t()
    @spec history_meta_filename() :: String.t()
    @spec history_state_filename() :: String.t()
    @spec latest_filename() :: String.t()
    @spec metadata(map(), map()) :: map()
    @spec packaged_path() :: String.t()
    @spec read(String.t(), keyword()) :: {:error, term()} | {:ok, map()}
    @spec schema_version() :: pos_integer()
    @spec snapshot_filename() :: String.t()
    @spec snapshot_id(map()) :: String.t()
    @spec snapshot_index_filename() :: String.t()
    @spec snapshot_meta_filename() :: String.t()
    @spec source_packaged_path() :: String.t()
    @spec sparse_schema_version() :: pos_integer()
    @spec supported_schema_versions() :: [pos_integer()]
    @spec to_sparse(map()) :: map()
    @spec verify(map()) :: :ok | {:error, term()}
    @spec verify_offer_identity(map()) :: :ok | {:error, term()}
    @spec write!(String.t(), map()) :: :ok
    @type integrity_policy() :: :off | :strict | :warn
  end

  public_api LLMDB.Snapshot.Builder do
    @function build: 0
    @function up_to_date?: 1
    @function write!: 1
    @spec build(keyword()) :: {:error, term()} | {:ok, artifact()}
    @spec up_to_date?(artifact(), keyword()) :: boolean()
    @spec write!(artifact(), keyword()) :: artifact()
    @type artifact() :: %{
            catalog: map(),
            catalog_path: String.t(),
            snapshot: map(),
            snapshot_id: String.t(),
            schema_version: pos_integer(),
            metadata: map(),
            output_dir: String.t(),
            snapshot_path: String.t(),
            metadata_path: String.t()
          }
  end

  public_api LLMDB.Snapshot.ReleaseStore do
    @function asset_url: 2
    @function config: 0
    @function download_history_archive: 1
    @function fetch_history_meta: 0
    @function fetch_latest: 0
    @function fetch_snapshot: 1
    @function fetch_snapshot_index: 0
    @function history_archive_asset_url: 1
    @function history_meta_asset_url: 1
    @function snapshot_asset_url: 1
    @function snapshot_meta_asset_url: 1
    @spec asset_url(String.t(), String.t(), keyword() | map()) :: String.t()
    @spec config(keyword() | map()) :: config()
    @spec download_history_archive(String.t(), keyword() | map()) :: :ok | {:error, term()}
    @spec fetch_history_meta(keyword() | map()) :: {:error, term()} | {:ok, map()}
    @spec fetch_latest(keyword() | map()) :: {:error, term()} | {:ok, map()}
    @spec fetch_snapshot(:latest | String.t(), keyword() | map()) ::
            {:error, term()}
            | {:ok, %{snapshot: map(), snapshot_id: String.t(), path: String.t()}}
    @spec fetch_snapshot_index(keyword() | map()) :: {:error, term()} | {:ok, [map()]}
    @spec history_archive_asset_url(String.t(), keyword() | map()) :: String.t() | nil
    @spec history_meta_asset_url(String.t(), keyword() | map()) :: String.t() | nil
    @spec history_tag(String.t()) :: String.t()
    @spec snapshot_asset_url(String.t(), keyword() | map()) :: String.t() | nil
    @spec snapshot_meta_asset_url(String.t(), keyword() | map()) :: String.t() | nil
    @spec snapshot_tag(String.t()) :: String.t()
    @type config() :: %{
            repo: String.t(),
            index_tag: String.t(),
            history_tag: String.t(),
            cache_dir: String.t()
          }
  end

  public_api LLMDB.Source do
    @callback load(opts()) :: {:error, term()} | {:ok, data()}
    @callback pull(opts()) :: pull_result()
    @optional_callbacks pull: 1
    @spec assert_canonical!(data()) :: :ok
    @type data() :: %{required(String.t()) => provider_map()}
    @type model_id() :: String.t()
    @type model_map() :: map()
    @type opts() :: map()
    @type provider_id() :: String.t() | atom()
    @type provider_map() :: map()
    @type pull_result() :: :noop | {:error, term()} | {:ok, String.t()}
  end

  public_api LLMDB.Sources.Anthropic do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.Google do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.InferenceNet do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.LLMAPI do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.Llmfit do
    @function load_index: 0
    @function load_raw: 0
    @spec load_index(map()) :: {:error, term()} | {:ok, %{optional(String.t()) => map()}}
    @spec load_raw(map()) :: {:error, term()} | {:ok, [map()]}
  end

  public_api LLMDB.Sources.Local do
  end

  public_api LLMDB.Sources.Meta do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.ModelsDev do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.OpenAI do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.OpenRouter do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.Superlinked do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.XAI do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Sources.Zenmux do
    @spec transform(map()) :: LLMDB.Source.data()
  end

  public_api LLMDB.Validate do
    @spec ensure_viable([LLMDB.Provider.t()], [LLMDB.Model.t()]) :: :ok | {:error, :empty_catalog}
    @spec validate_model(map()) :: {:error, term()} | {:ok, LLMDB.Model.t()}
    @spec validate_model_overlay(map()) :: {:error, term()} | {:ok, map()}
    @spec validate_models([map()]) :: {:ok, [LLMDB.Model.t()], non_neg_integer()}
    @spec validate_provider(map()) :: {:error, term()} | {:ok, LLMDB.Provider.t()}
    @spec validate_provider_overlay(map()) :: {:error, term()} | {:ok, map()}
    @spec validate_providers([map()]) :: {:ok, [LLMDB.Provider.t()], non_neg_integer()}
    @spec validate_runtime_contract([LLMDB.Provider.t()], [LLMDB.Model.t()]) ::
            :ok | {:error, {:invalid_runtime_contract, [map()]}}
  end

  public_api Mix.Tasks.LlmDb.Build do
  end

  public_api Mix.Tasks.LlmDb.History.Check do
  end

  public_api Mix.Tasks.LlmDb.History.MigrateGit do
  end

  public_api Mix.Tasks.LlmDb.History.Rebuild do
  end

  public_api Mix.Tasks.LlmDb.History.Sync do
  end

  public_api Mix.Tasks.LlmDb.Npm.Export do
  end

  public_api Mix.Tasks.LlmDb.Pull do
  end

  public_api Mix.Tasks.LlmDb.Snapshot.Fetch do
  end

  public_api Mix.Tasks.LlmDb.Snapshot.Publish do
  end

  public_api Mix.Tasks.LlmDb.Snapshot.Sqlite do
  end

  public_api Mix.Tasks.LlmDb.Version do
  end
end
