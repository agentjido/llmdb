# Find an exact offer

A price audit needs the exact model row and the version of the data that
supplied it. Keep the provider and model ID separate. This also preserves
model IDs that contain a colon or a slash.

Run the [lookup](lookup.exs) from the project root.

```sh
mix run examples/01_catalog/01_01_lookup/lookup.exs
```

The script prints the provider, model ID and snapshot ID. The snapshot ID
can change when the package updates its catalog. Use `catalog: :base` for
the bundled index. Omit it to include installed offers. With `match: :exact`,
an alias alone cannot select a row. Handle `{:error, :not_found}` when the
caller supplies the ID.

Check the example against the current catalog.

```sh
mix test test/examples/01_catalog/01_01_lookup
```
