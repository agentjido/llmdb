# Kiln CI

The `Kiln / CI` commit status shows the result of a private Kiln job.
During the pilot, Kiln accepts non-forced pushes by the approved account
to `main` and `kiln/verify-ci`. The job checks the exact source commit.
Keep GitHub-hosted checks enabled for pull requests and forks.

Kiln builds the catalog in the development environment, runs tests in the
test environment and checks production consumers. Use a disposable checkout
for this sequence. The build writes generated files into that checkout.

```sh
export MIX_ENV=test
mix deps.get --check-locked
MIX_ENV=dev mix deps.get --check-locked
MIX_ENV=dev mix llm_db.build --install-source
mix format --check-formatted
mix compile --warnings-as-errors
mix test --seed 0
bash .github/workflows/scripts/verify_consumer_builds.sh
```

Verify that the consumer checks finish successfully. Do not commit generated
artifacts or refresh the catalog from external providers during this check.
