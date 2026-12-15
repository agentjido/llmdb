# A production Git/path dependency compiles only lib/ into its application.
# Load the checkout-only adapters into this short-lived VM when necessary.
unless Code.ensure_loaded?(LLMDB.Engine) do
  files =
    ~w(build/* engine engine/* enrich/* schema/* sources/* config digest execution_contract
       merge normalize source maintenance/local_source snapshot snapshot/sparse)
    |> Enum.flat_map(&Path.wildcard("maintainer/llm_db/#{&1}.ex"))

  {:ok, _, _} = Kernel.ParallelCompiler.compile(files, return_diagnostics: true)
end

config = Config.Reader.read!("maintainer/config.exs", env: :prod)
Application.put_all_env(config)
[output] = System.argv()
{:ok, catalog, _inputs} = LLMDB.Engine.build_catalog()
LLMDB.Build.Catalog.build!(catalog, output)
