#!/usr/bin/env bash
# Print the digest of the reviewed public API contracts in test/plumbline/api.
# test/plumbline/api.lock records it. A change needs maintainer approval.
set -euo pipefail

find test/plumbline/api -type f -name '*.exs' -print0 |
  LC_ALL=C sort -z |
  xargs -0 sha256sum |
  sha256sum |
  cut -d ' ' -f 1
