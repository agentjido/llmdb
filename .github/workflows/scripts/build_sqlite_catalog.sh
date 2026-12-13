#!/usr/bin/env bash
set -euo pipefail

sync_history=false
if [[ "${1:-}" == --sync-history ]]; then
  sync_history=true
  shift
fi

snapshot=$1
history_dir=$2
output_dir=$3

mix compile

if "$sync_history"; then
  mix llm_db.history.check
  mix llm_db.history.sync --output-dir "$history_dir"
  mix llm_db.history.check --output-dir "$history_dir"
fi

mkdir "$output_dir"
trap 'rm -rf "$output_dir"' EXIT
manifest="$output_dir/catalog.sqlite.manifest.json"

mix llm_db.snapshot.sqlite \
  --snapshot "$snapshot" \
  --history-dir "$history_dir" \
  --output "$output_dir/catalog.sqlite" > "$manifest"

jq -e '.path = "catalog.sqlite"' "$manifest" > "$manifest.tmp"
mv "$manifest.tmp" "$manifest"
trap - EXIT
