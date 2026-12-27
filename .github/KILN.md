# Kiln CI

This review branch describes the proposed Kiln check. Keep the existing
GitHub-hosted checks enabled during the pilot. The commands below reproduce
the test sequence without access to the controller.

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
