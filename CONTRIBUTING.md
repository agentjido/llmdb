# Contributing to LLM DB

Thank you for your interest in contributing to LLM DB! This guide outlines the expectations and requirements for contributions.

## Table of Contents

- [Core Principles](#core-principles)
- [Development Setup](#development-setup)
- [Testing Requirements](#testing-requirements)
- [Code Quality Standards](#code-quality-standards)
- [Commit Message Convention](#commit-message-convention)
- [Pull Request Process](#pull-request-process)
- [Provider Data Contributions](#provider-data-contributions)
- [Questions?](#questions)

## Core Principles

LLM DB is a model metadata catalog with fast, capability-aware lookups. We value:

1. **Data Accuracy**: Provider data must be accurate and up-to-date
2. **Quality Over Speed**: Code must pass all quality checks before review
3. **Conventional Commits**: All commits must follow the conventional commits specification
4. **Test Coverage**: New features require comprehensive tests

## Development Setup

```bash
# Clone the repository
git clone https://github.com/agentjido/llmdb.git
cd llmdb

# Install dependencies
mix deps.get

# Install git hooks (enforces conventional commits)
mix git_hooks.install

# Verify setup
mix test
mix quality
```

### Git Hooks

We use [`git_hooks`](https://hex.pm/packages/git_hooks) to enforce commit message conventions:

```bash
mix git_hooks.install
```

This installs a `commit-msg` hook that validates your commit messages follow the conventional commits specification. See [Commit Message Convention](#commit-message-convention) for details.

## Testing Requirements

```bash
# Run all tests
mix test

# Run tests with coverage
mix test --cover

# Run specific test file
mix test test/llm_db/your_test.exs
```

## Code Quality Standards

Run `mix plumbline.ci` on Elixir 1.20 with the locked Plumbline revision.
The local `LLMDB.Checks.Catalog` step runs `mix catalog.verify`. It reads
the generated catalog with strict integrity checks and builds it again
from the same inputs. The revision must match. It writes only to `_build`.

Run `mix plumbline --only obligations` to check the behavior contracts.
The tariff contract checks both sides of a price boundary, missing
context, overlapping rates and duplicate discounts. Review the evidence
in `mix plumbline --report` before proposing a stronger lock.

### Check pricing scenarios

The [pricing feature](test/contracts/features/pricing.feature) describes
the three cases of `llmdb.pricing.I1` in the
[standard](test/plumbline/standard.exs). Plumbline checks that the IDs
match and runs the [ExUnit tests](test/plumbline/behavior/pricing_test.exs)
against a local fixture. A batch request pays USD 2 per million input
tokens. A synchronous request pays USD 4. A request without an API must
return a missing context error.

```sh
mix plumbline.behavior --feature pricing
mix plumbline.behavior --scenario batch --agent
mix plumbline.ci
mix plumbline.climb
```

The first two commands leave the saved assessment unchanged. Run CI to
update the results for all named cases and the separate tariff tests.
Review changes to the feature with the assertions and the pricing fixture.

### Check what a passing price test can miss

Run the following commands after CI passes. The challenge changes one
expression at a time in a separate Elixir process. It runs only the
tests for this obligation. A change that the tests miss can give the
challenge exit code 1. Read the climb even if that happens.

```sh
mix plumbline.climb --agent --limit 1
mix plumbline.challenge llmdb.pricing.I1
mix plumbline.climb --limit 1
```

For example, the batch and synchronous tests checked the price and
`per: 1_000_000`. Both still passed when a mutation removed the
`unit` field. The [additional tests](test/contracts/strength/pricing_test.exs)
use the same fixture and require `unit: "token"`. They keep the approved
tests and case IDs intact.

Here is the pricing section of the climb after that change.

```text
  llmdb.pricing.I1 · complete · LLMDB.Pricing · 110 killed, 240 survived, 0 timed out, 13 invalid
    llmdb.pricing.I1/batch · 95 detected · 11 unique
    llmdb.pricing.I1/sync · 83 detected · 4 unique
    llmdb.pricing.I1/unknown_api · 72 detected · 8 unique
```

The original three tests caught 103 of the same 350 valid changes.
Both new tests caught the same seven missed changes. The total counts
each change once. The challenge covers the entire pricing module.
Some survivors affect other behavior. Check each change against the
feature before adding an assertion.

To repeat the comparison, save the full climb JSON and
`cover/plumbline/challenges/llmdb.pricing.I1.json` before editing a test.
Run CI and the same challenge again. Compare the `specification` and
`challenge_set` values and check that the pricing source and fixture
stayed the same. A focused challenge with `--only` can confirm one
change. It cannot replace the full comparison.

All contributions must pass these checks:

### Formatting
```bash
mix format
mix format --check-formatted  # CI check
```

### Compilation
```bash
mix compile --warnings-as-errors
```

### Static Analysis
```bash
mix dialyzer
```

### Linting
```bash
mix credo --strict
```

### Combined Check
```bash
mix quality  # Runs all of the above
```

## Commit Message Convention

We use [Conventional Commits](https://www.conventionalcommits.org/) enforced by `git_ops`. All commit messages must follow this format:

```
<type>[optional scope]: <description>

[optional body]

[optional footer(s)]
```

### Types

| Type | Description |
|------|-------------|
| `feat` | A new feature |
| `fix` | A bug fix |
| `docs` | Documentation only changes |
| `style` | Changes that don't affect code meaning (formatting) |
| `refactor` | Code change that neither fixes a bug nor adds a feature |
| `perf` | Performance improvement |
| `test` | Adding or correcting tests |
| `chore` | Changes to build process or auxiliary tools |
| `ci` | CI configuration changes |

### Examples

```bash
# Feature
git commit -m "feat(providers): add support for new LLM provider"

# Bug fix
git commit -m "fix(lookup): resolve capability filtering edge case"

# Breaking change
git commit -m "feat(api)!: change model metadata schema"
```

### Validation

The `git_hooks` commit-msg hook will reject non-conforming commits:

```bash
# This will be rejected
git commit -m "updated provider data"

# This will pass
git commit -m "feat(providers): add Claude 3.5 Sonnet model metadata"
```

## Pull Request Process

1. **Create a Feature Branch**
   ```bash
   git checkout -b feat/your-feature-name
   ```

2. **Develop with Tests**
   - Write tests first (TDD encouraged)
   - Run quality checks frequently

3. **Verify Everything Passes**
   ```bash
   mix catalog.verify
   mix test
   mix quality
   ```

4. **Update Documentation**
   - Add/update module docs
   - Update README if needed
   - Do **NOT** edit `CHANGELOG.md` (it is auto-generated by git_ops)

5. **Submit Pull Request**
   - Use descriptive title following conventional commits
   - Reference related issues
   - Include test output

### PR Checklist

- [ ] All tests pass (`mix test`)
- [ ] Quality checks pass (`mix quality`)
- [ ] Catalog inputs verify (`mix catalog.verify`)
- [ ] New tests added for new functionality
- [ ] Documentation updated
- [ ] I have **NOT** edited `CHANGELOG.md` (it is auto-generated by git_ops)
- [ ] Commit messages follow conventional commits

## Provider Data Contributions

The JSON files in `priv/llm_db/providers/` and
`priv/llm_db/snapshot.json` are **generated** — do not edit or stage them in a
catalog pull request. The serialized `main` integration workflow owns the
compact snapshot.

To contribute model data changes:

1. **Edit TOML source files** in `priv/llm_db/local/<provider>/`
   - Each provider has a directory (e.g., `priv/llm_db/local/google/`)
   - Each model has its own TOML file (e.g., `gemini-embedding-001.toml`)
   - See existing files for the expected format
2. **Verify** the effective generated catalog: `mix catalog.verify`
3. **Commit** the source and test changes, but not `priv/llm_db/snapshot.json`
4. **Validate** the data with `mix test` and `mix quality`

After merge, the `Integrate Catalog Snapshot` workflow rebuilds the compact
snapshot from the combined `main` inputs, validates it, and publishes its
history observation. See
[`guides/snapshot-ownership.md`](guides/snapshot-ownership.md) for the ownership
and migration decision.

### Example: Adding embedding capabilities to a model

```toml
# priv/llm_db/local/google_vertex/gemini-embedding-001.toml
id = "gemini-embedding-001"
name = "Gemini Embedding 001"

[capabilities.embeddings]
min_dimensions = 768
max_dimensions = 3072
default_dimensions = 3072
```

### Provider Data Format

See `guides/model-spec-formats.md` for the complete data format reference.

## Questions?

- **Documentation**: Check the guides/ directory
- **Issues**: Open an issue for questions or bug reports
- **Discussions**: Use GitHub Discussions for general questions

## License

By contributing to LLM DB, you agree that your contributions will be licensed under the Apache-2.0 License.

---

Thank you for helping make LLM DB better!
