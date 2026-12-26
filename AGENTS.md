# AGENTS.md

## Commands

- **Setup**: `mix setup` (install deps, git hooks auto-install on compile)
- **Test all**: `mix test`
- **Test single file**: `mix test test/path/to/file_test.exs`
- **Test single test**: `mix test test/path/to/file_test.exs:12` (line number)
- **Test with coverage**: `mix test --cover`
- **Format code**: `mix format`
- **Compile**: `mix compile`
- **Quality check**: `mix quality` (format, compile warnings, dialyzer, credo)
- **Build local snapshot artifact**: `mix llm_db.build`
- **Verify catalog inputs**: `mix catalog.verify` (does not modify the tracked snapshot)
- **Cold/warm catalog benchmark**: `mix run --no-start bench/catalog_startup.exs [--samples 5] [--drop-file-cache]` (fresh BEAMs per cold sample, offline)
- **Pull upstream metadata**: `mix llm_db.pull`
- **Publish snapshot to GitHub Releases**: `mix llm_db.snapshot.publish`
- **Fetch published snapshot locally**: `mix llm_db.snapshot.fetch --ref latest`
- **Migrate reachable Git history (one-time)**: `mix llm_db.history.migrate_git`
- **Rebuild/publish history bundle**: `mix llm_db.history.rebuild --publish`
- **Sync published history bundle**: `mix llm_db.history.sync`
- **Check published history drift**: `mix llm_db.history.check --allow-missing`
- **Dependencies**: `mix deps.get`
- **Release**: `mix llm_db.version && mix git_ops.release && git push && git push --tags` (bumps to date-based version, generates release notes from Git history, tags, and pushes)

## Agent checks

Six commands in `.agents/` reuse the Mix tasks above and save a report per run.
They need only this checkout, Python 3.10+ and Elixir; `--help`, `preflight`,
`resume` and `summarize` never start Mix.

| Command | What it does |
|---------|--------------|
| `.agents/setup [--no-plt]` | `mix deps.get --check-locked` (the only network step: hex.pm and GitHub), dev and test compile, Dialyzer PLT. Dev compile installs the git hooks below. A second run reuses Mix's manifests. |
| `.agents/preflight` | Lists missing prerequisites with the exact recovery command. |
| `.agents/resume` | After a restore, compares tools, `mix.lock` and catalog inputs with the last passing setup. |
| `.agents/verify [--quick]` | Full: `mix plumbline`, `mix catalog.verify`, an exact lookup with its revision, `mix test test/plumbline test/contracts`, `mix test`, `mix quality`. Without Elixir 1.20, Plumbline is skipped, `mix catalog.verify` runs alone and the run is incomplete. `--quick`: `mix catalog.verify` and the lookup only. |
| `.agents/benchmark` | `test/perf/catalog_test.exs` once with `--only bench` (reduction counts) and once with `--only load` (concurrent readers). Each must select exactly one test, so a test that loses its tag cannot pass unnoticed. |
| `.agents/summarize <run-dir> [--json]` | Reads a saved run: verdict and first actionable problem. It names only known diagnoses (failed required Plumbline check with its measured value against the minimum, invalid catalog field, failed test count) and the relative log path; raw log lines stay in the log. |

Each run writes `tmp/agents/runs/<run>/summary.json` (schema v1: SHA, dirty
state, lockfile and input digests, tool versions, scope, steps with command,
status, exit code, duration, test counts and relative log path) and keeps logs
in that ignored directory. A run is `passed`, `failed` (exit code of the first
failed step) or `incomplete` (exit 3: a skipped prerequisite, an interrupted run,
or a zero exit with no ExUnit summary or no selected tests). Test counts are
read from both the Elixir 1.20 `Result:` line and the older `N tests, M failures`
line; they never turn a nonzero exit into a pass. `summarize` exits 3 when a passing run no
longer matches the checkout. A final guard step fails the run if
`priv/llm_db/snapshot.json`, history, pinned inputs, the index, branches or
worktrees changed. The commands never pull upstream data, pass
`--install-source`, or publish.

```bash
.agents/setup && .agents/verify --quick; .agents/summarize "$(ls -d tmp/agents/runs/*-verify-quick | tail -1)"
```

CI still owns the API approval against the pull request base, the
Elixir/OTP matrix, the NPM package check and snapshot integration. Test the
commands offline with `python3 -m unittest discover -s .agents/tests`.

## Public API

Keep the public declarations of every public module consistent with
[the API tests](test/plumbline/api/). Preserve the named cases in
[`.plumbline.exs`](.plumbline.exs) and the separate
[contract obligations](test/contracts/llmdb). Run
`mix test test/plumbline test/contracts` and `mix plumbline` on Elixir 1.20.
If an API change is intentional, show the declaration diff to the maintainer
for review before changing a contract or `test/plumbline/api.lock`.

## Git Hooks

Hooks auto-install via `git_hooks` on `mix compile` in dev:

| Hook | Action |
|------|--------|
| **commit-msg** | Validates conventional commit format via `git_ops.check_message` |
| **pre-commit** | `mix format --check-formatted` and `mix catalog.verify` |
| **pre-push** | `mix test` and `mix quality` |

Hooks run against the whole working tree, so `mix catalog.verify` in pre-commit
also sees unstaged input edits.

Conventional commit types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`
- Do not modify `CHANGELOG.md`; release notes are generated from Git history during release, so keep changes focused on proper Conventional Commits.

## Configuration

### Development/Test (default in dev.exs and test.exs)

```elixir
config :llm_db,
  compile_embed: false,     # Load from file at runtime
  integrity_policy: :warn   # Warn on hash mismatch instead of failing
```

With `:warn` policy, snapshot regeneration via `mix llm_db.build` triggers automatic recompilation on next `mix test` or `mix compile` - no need for manual `mix clean`.

### Production

Use compile-time embedded snapshot to eliminate runtime atom creation and file I/O:

```elixir
# config/prod.exs
config :llm_db,
  compile_embed: true,       # Embed snapshot at compile time
  integrity_policy: :strict, # Fail on any hash mismatch (default)
  filter: %{
    allow: :all,  # or restrict to specific providers
    deny: %{}
  }
```

## Architecture

- **Type**: Elixir library providing fast, persistent_term-backed LLM model metadata catalog
- **Core modules**: `LLMDB` (main API), `LLMDB.Engine` (ETL pipeline), `LLMDB.Store` (persistent_term storage)
- **Data structures**: `LLMDB.Provider`, `LLMDB.Model` with Zoi validation schemas in `lib/llm_db/schema/`
- **Storage**: O(1) lock-free queries via `:persistent_term`, packaged catalog snapshot in `priv/llm_db/snapshot.json`
- **Generated snapshot ownership**: catalog PRs change mergeable inputs/tests; serialized `main` automation owns `priv/llm_db/snapshot.json`
- **ETL Pipeline**: Ingest → Normalize → Validate → Merge → Enrich → Filter → Index + Publish (7 stages)
- **Startup**: Catalog loads on first use. `LLMDB.load/1` allows an explicit load before the first query.

## Code Style

- **Validation**: Use `Zoi.parse/2` for all schema validation and defaulting (not NimbleOptions or typed_struct)
- **Format**: Run `mix format` before committing (configured in .formatter.exs)
- **Naming**: Snake_case for functions/vars, PascalCase for modules, atoms for provider IDs (`:openai`, `:anthropic`)
- **Error handling**: Return `{:ok, result}` or `{:error, reason}` tuples, use `:error` atom for simple failures
- **Specs**: Provider IDs are atoms, model IDs are strings, spec format is `"provider:model"`
- **Tests**: Use `async: false` for tests that modify Store, `setup` blocks to clear state with `Store.clear!()`
- **Atom safety**: Use `String.to_existing_atom/1` for runtime conversions; `String.to_atom/1` only in build-time code (mix tasks, Engine normalization with `unsafe: true` flag)
