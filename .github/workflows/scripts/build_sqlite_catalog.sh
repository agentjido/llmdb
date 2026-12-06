#!/usr/bin/env bash
set -euo pipefail

snapshot=$1
history_dir=$2
output_dir=$3

mix compile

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
