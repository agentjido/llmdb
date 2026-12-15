# A production Git/path dependency compiles only lib/ into its application.
# Load the checkout-only adapters into this short-lived VM when necessary.
unless Code.ensure_loaded?(LLMDB.Engine) do
  {:ok, _, _} =
    Kernel.ParallelCompiler.compile(Path.wildcard("maintainer/llm_db/**/*.ex"),
      return_diagnostics: true
    )
end

config = Config.Reader.read!("maintainer/config.exs", env: :prod)
Application.put_all_env(config)
[output] = System.argv()
{:ok, artifact} = LLMDB.Snapshot.Builder.build(require_complete: true)
LLMDB.Build.Catalog.build!(artifact.snapshot, output)
