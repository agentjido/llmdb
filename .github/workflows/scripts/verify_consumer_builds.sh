#!/usr/bin/env bash
set -euo pipefail

project_root=$(git rev-parse --show-toplevel)
source_commit=$(git rev-parse HEAD)
qa_root=$(mktemp -d "${TMPDIR:-/tmp}/llmdb-consumers.XXXXXX")
trap 'rm -rf "$qa_root"' EXIT

write_consumer() {
  local directory=$1
  local app_name=$2
  local dependency=$3

  mkdir -p "$directory/config" "$directory/lib"

  cat >"$directory/mix.exs" <<EOF
defmodule LLMDBConsumer.MixProject do
  use Mix.Project

  def project do
    [
      app: :$app_name,
      version: "0.1.0",
      elixir: "~> 1.18",
      escript: [main_module: LLMDBConsumer.Check],
      deps: [$dependency]
    ]
  end

  def application, do: [extra_applications: [:logger]]
end
EOF

  cat >"$directory/config/config.exs" <<EOF
import Config

EOF

  cat >"$directory/lib/consumer_check.ex" <<'EOF'
defmodule LLMDBConsumer.Check do
  def main(_args), do: run!()

  def run! do
    {:ok, model} = LLMDB.model("openai:gpt-6.2-sol")
    true = model.provider == :openai
    {:ok, %{id: "gpt-3.5-turbo"}} = LLMDB.model("openai:gpt-3.5-turbo")
    {:ok, %{id: :albert}} = LLMDB.provider(:albert)
    {:ok, %{id: "gpt-oss-120b"}} = LLMDB.model("albert:gpt-oss-120b")
    {:ok, %{id: "gpt-oss-120b"}} = LLMDB.model("albert:openweight-large")
    {:ok, %{id: "us.amazon.ergo-1.0", catalog_only: true}} =
      LLMDB.model("amazon_bedrock:us.amazon.ergo-1.0")
    {:ok, %{id: "global.amazon.ergo-1.0", catalog_only: true}} =
      LLMDB.model("amazon_bedrock:global.amazon.ergo-1.0")
    {:ok, ^model, %{snapshot_id: revision}} =
      LLMDB.model(:openai, "gpt-6.2-sol", match: :exact, with_revision: true)
    ^revision = System.fetch_env!("EXPECTED_SNAPSHOT")
    %{snapshot_id: ^revision} = LLMDB.loaded_catalog_revision()
    true = function_exported?(LLMDB, :load, 1)
    nil = LLMDB.Store.snapshot()
    {:ok, %{extra: %{"wire_protocol" => "openai_responses"}}} = LLMDB.model("azure:gpt-5.4-mini")
    families = JSON.decode!(System.fetch_env!("EXPECTED_VERTEX_FAMILIES"))
    true = map_size(families) > 0

    for {id, family} <- families do
      true = is_binary(family) and family != ""
      {:ok, %{id: ^id, extra: %{"family" => ^family}}} =
        LLMDB.model(:google_vertex, id, match: :exact)
    end

    {:ok, ^model} = LLMDB.model("openai:gpt-6.2-sol")
    {:ok, %{id: "gpt-3.5-turbo"}} = LLMDB.model("openai:gpt-3.5-turbo")
    {:ok, %{id: "gpt-oss-120b"}} = LLMDB.model("albert:gpt-oss-120b")
    :ok
  end
end
EOF
}

verify_consumer() {
  local directory=$1
  (
    cd "$directory"
    MIX_ENV=prod mix deps.get
    MIX_ENV=prod mix deps.compile
    MIX_ENV=prod mix run -e 'LLMDBConsumer.Check.run!()'
  )
}

EXPECTED_SNAPSHOT=$(jq -r '.snapshot_id' "$project_root/priv/llm_db/snapshot.json")
EXPECTED_VERTEX_FAMILIES=$(jq -ce '
  .providers.google_vertex.models
  | with_entries(select(.key | startswith("deepseek-ai/")))
  | map_values(.extra.family)
' "$project_root/priv/llm_db/snapshot.json")
export EXPECTED_SNAPSHOT EXPECTED_VERTEX_FAMILIES

path_consumer="$qa_root/path-consumer"
write_consumer "$path_consumer" "llmdb_path_consumer" "{:llm_db, path: \"$project_root\"}"
verify_consumer "$path_consumer"

git_consumer="$qa_root/git-consumer"
git_source="$qa_root/git-source"
mkdir -p "$git_source"
# The checked-out inputs must compile offline without either generated file.
git archive "$source_commit" -- . ':!priv/llm_db/snapshot.json' | tar -x -C "$git_source"
test ! -e "$git_source/priv/llm_db/snapshot.json"
test ! -e "$git_source/priv/llm_db/catalog.cdb"
git -C "$git_source" init --quiet --initial-branch=main
git -C "$git_source" config user.email "ci@llmdb.local"
git -C "$git_source" config user.name "LLMDB CI"
git -C "$git_source" add --all
git -C "$git_source" commit --quiet -m "test: materialize checked-out source"
git_source_commit=$(git -C "$git_source" rev-parse HEAD)

write_consumer "$git_consumer" "llmdb_git_consumer" \
  "{:llm_db, git: \"file://$git_source\", ref: \"$git_source_commit\"}"
verify_consumer "$git_consumer"

hex_archive="$qa_root/llm_db.tar"
hex_outer="$qa_root/hex-outer"
hex_package="$qa_root/hex-package"
mkdir -p "$hex_outer" "$hex_package"
(
  cd "$project_root"
  mix compile --no-prune-code-paths
  mix hex.build --output "$hex_archive"
)
tar -xf "$hex_archive" -C "$hex_outer"
tar -xzf "$hex_outer/contents.tar.gz" -C "$hex_package"
test ! -e "$hex_package/maintainer"
test ! -e "$hex_package/archive"
test "$(find "$hex_package/priv" -type f -print)" = "$hex_package/priv/llm_db/catalog.cdb"
cmp "$project_root/priv/llm_db/catalog.cdb" "$hex_package/priv/llm_db/catalog.cdb"
test ! -e "$hex_package/lib/llm_db/engine.ex"
test ! -e "$hex_package/lib/llm_db/snapshot/builder.ex"
test "$(find "$hex_package/lib/mix/tasks" -type f -print)" = "$hex_package/lib/mix/tasks/llm_db.model.install.ex"
if grep -Eq '\{<<"app">>,<<"(dotenvy|igniter|toml)">>\}' "$hex_outer/metadata.config"; then
  echo "Hex archive declares a checkout-only dependency" >&2
  exit 1
fi
test ! -e "$hex_package/lib/llm_db/sources/openai.ex"
test ! -e "$hex_package/lib/llm_db/sources/remote.ex"
test ! -e "$hex_package/lib/llm_db/history/rebuilder.ex"
test ! -e "$hex_package/lib/llm_db/snapshot/sqlite.ex"

npm_export="$qa_root/npm-export"
(
  cd "$project_root"
  mix llm_db.npm.export --output "$npm_export"
)
npm_snapshot_id=$(jq -r '.snapshot_id' "$npm_export/manifest.json")

if [[ "$EXPECTED_SNAPSHOT" != "$npm_snapshot_id" ]]; then
  echo "NPM snapshot identity does not match the verified source snapshot" >&2
  exit 1
fi

hex_consumer="$qa_root/hex-consumer"
write_consumer "$hex_consumer" "llmdb_hex_consumer" "{:llm_db, path: \"$hex_package\"}"
verify_consumer "$hex_consumer"
(
  cd "$hex_consumer"
  MIX_ENV=prod mix run --no-compile -e '
    false = Code.ensure_loaded?(LLMDB.Engine)
    false = Code.ensure_loaded?(LLMDB.Snapshot.Builder)
    false = Code.ensure_loaded?(LLMDB.Maintenance.Pricing)
    false = Code.ensure_loaded?(LLMDB.MixTask)
    %{components: [], unresolved: []} = LLMDB.Pricing.components_for(%{})
    false = function_exported?(LLMDB.Pricing, :select_components, 2)

    Mix.Task.load_all()
    ["llm_db.model.install"] =
      Mix.Task.all_modules()
      |> Enum.map(&Mix.Task.task_name/1)
      |> Enum.filter(&String.starts_with?(&1, "llm_db."))
  '
)


(
  cd "$hex_consumer"
  MIX_ENV=prod mix run --no-compile -e '
    {:ok, %{id: "claude-haiku-4-5-20251001"}} = LLMDB.model("anthropic:claude-haiku-4-5")
    {:error, {:not_found, :openai, "gpt-6.2-sol@logger"}} =
      LLMDB.model("openai:gpt-6.2-sol@logger", request: true)
    {:ok, %{id: :openai}} = LLMDB.provider(:openai)
    [_ | _] = LLMDB.models(:openai)
    [{:openai, _} | _] = LLMDB.candidates(scope: :openai, require: [chat: true])
    true = Code.ensure_loaded?(LLMDB.Loader)
    nil = LLMDB.Store.snapshot()
    {:ok, _view} = LLMDB.load([])
    {:ok, %{id: "gpt-6.2-sol"}} = LLMDB.model("openai:gpt-6.2-sol")
    {:ok, %{id: "gpt-oss-120b"}} = LLMDB.model("albert:gpt-oss-120b")
    :ok = LLMDB.Store.clear!()
    false = Code.ensure_loaded?(LLMDB.History)
    false = Code.ensure_loaded?(LLMDB.Snapshot)
    false = :code.is_loaded(LLMDB.Snapshot)

    path = Application.app_dir(:llm_db, "priv/llm_db/catalog.cdb")
    original = File.read!(path)

    try do
      <<first, remaining::binary>> = original
      File.write!(path, <<Bitwise.bxor(first, 1), remaining::binary>>)
      :ok = LLMDB.PackagedLookup.clear()
      {:error, :catalog_checksum} = LLMDB.model("openai:gpt-6.2-sol")
      {:error, :catalog_checksum} = LLMDB.provider(:openai)
    after
      File.write!(path, original)
    end
  '
)

# Run the standalone file outside the project, with no unpacked priv directory.
(
  cd "$hex_consumer"
  echo 'config :llm_db, compile_embed: true' >>config/config.exs
  MIX_ENV=prod mix deps.compile llm_db --force
  MIX_ENV=prod mix escript.build
  cd "$qa_root"
  ./hex-consumer/llmdb_hex_consumer
)
