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
  local embed=${4:-true}

  mkdir -p "$directory/config" "$directory/lib"

  cat >"$directory/mix.exs" <<EOF
defmodule LLMDBConsumer.MixProject do
  use Mix.Project

  def project do
    [
      app: :$app_name,
      version: "0.1.0",
      elixir: "~> 1.18",
      deps: [$dependency]
    ]
  end

  def application, do: [extra_applications: [:logger]]
end
EOF

  cat >"$directory/config/config.exs" <<EOF
import Config

config :llm_db,
  compile_embed: $embed,
  integrity_policy: :strict
EOF

  cat >"$directory/lib/consumer_check.ex" <<'EOF'
defmodule LLMDBConsumer.Check do
  def run! do
    {:ok, model} = LLMDB.model("openai:gpt-4o")
    true = model.provider == :openai
    {:ok, albert} = LLMDB.model("albert:gpt-oss-120b")
    true = albert.provider == :albert
    if LLMDB.Packaged.cdb_source() do
      nil = LLMDB.Catalog.snapshot()
    end

    expected_id = System.fetch_env!("LLMDB_SOURCE_SNAPSHOT_ID")
    {:ok, full} = LLMDB.load()
    ^expected_id = full.meta.source_snapshot_id

    if LLMDB.Packaged.cdb_source() do
      {:ok, snapshot} = LLMDB.Packaged.load()
      {:ok, source} = LLMDB.Snapshot.read(System.fetch_env!("LLMDB_SOURCE_SNAPSHOT"))
      ^source = snapshot

      fixture_dir = System.fetch_env!("LLMDB_COMPAT_FIXTURES")
      v1 = Path.join(fixture_dir, "catalog-v1.json")
      v2 = Path.join(fixture_dir, "catalog-sparse-v2.json")
      LLMDB.Generated.ProviderRegistry.Source.load!(v1)
      {:ok, round_one} = LLMDB.load(snapshot_source: {:file, v1})
      {:ok, round_two} = LLMDB.load(snapshot_source: {:file, v2})
      true = round_one.models_by_key == round_two.models_by_key
      true = round_one.aliases_by_key == round_two.aliases_by_key

      Application.put_env(:llm_db, :history_dir, System.fetch_env!("LLMDB_HISTORY_FIXTURE"))
      {:ok, [event | _]} = LLMDB.History.recent(10)
      {:ok, [_ | _]} = LLMDB.History.timeline(event["provider"], event["model_id"])
    end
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

export LLMDB_SOURCE_SNAPSHOT="$project_root/priv/llm_db/snapshot.json"
LLMDB_SOURCE_SNAPSHOT_ID=$(jq -r '.snapshot_id' "$LLMDB_SOURCE_SNAPSHOT")
export LLMDB_SOURCE_SNAPSHOT_ID
export LLMDB_COMPAT_FIXTURES="$project_root/test/fixtures/snapshots"
export LLMDB_HISTORY_FIXTURE="$project_root/priv/llm_db/history"

path_consumer="$qa_root/path-consumer"
write_consumer "$path_consumer" "llmdb_path_consumer" "{:llm_db, path: \"$project_root\"}"
verify_consumer "$path_consumer"

git_consumer="$qa_root/git-consumer"
git_source="$qa_root/git-source"
mkdir -p "$git_source"
git archive "$source_commit" | tar -x -C "$git_source"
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
  mix hex.build --output "$hex_archive"
)
tar -xf "$hex_archive" -C "$hex_outer"
tar -xzf "$hex_outer/contents.tar.gz" -C "$hex_package"

catalog="$hex_package/priv/llm_db/catalog.cdb"
test -f "$catalog"
test ! -f "$hex_package/priv/llm_db/snapshot.json"

catalog_bytes=$(wc -c < "$catalog")
archive_bytes=$(wc -c < "$hex_archive")
echo "Hex archive: $archive_bytes bytes. Installed catalog file: $catalog_bytes bytes."
if (( catalog_bytes > 2000000 )); then
  echo "Hex catalog exceeds the 2 MB soft target."
fi

npm_catalog="$qa_root/npm-catalog.cdb"
node "$project_root/scripts/build-cdb.mjs" "$LLMDB_SOURCE_SNAPSHOT" "$npm_catalog"
cmp "$catalog" "$npm_catalog"

for embed in false true; do
  hex_consumer="$qa_root/hex-consumer-$embed"
  write_consumer "$hex_consumer" "llmdb_hex_consumer" "{:llm_db, path: \"$hex_package\"}" "$embed"
  verify_consumer "$hex_consumer"
done
