# Cold catalog startup versus warm exact lookup, offline.
#
#     mix run --no-start bench/catalog_startup.exs [--samples 5] [--reads 1000]
#       [--drop-file-cache] [--json path]
#
# The driver compiles the project and starts each cold sample in a fresh BEAM
# with `elixir -pa <build ebins> bench/catalog_startup.exs --worker <phase>`,
# so no sample reuses a loaded module, ETS cache or :persistent_term entry.
# Every sample starts the :llm_db application and reads the same exact ID from
# the compiled catalog (priv/llm_db/catalog.cdb). Nothing is fetched or written
# outside the optional --json file.
#
# Phases:
#
#   * first_lookup  fresh BEAM, application start, first exact lookup
#   * load_lookup   fresh BEAM, application start, LLMDB.load([]), exact lookup,
#                   then an identical second LLMDB.load([])
#   * warm          one BEAM: repeated exact lookups on the lazy index, then on
#                   the view LLMDB.load([]) stores, single and eight readers
#
# Cold samples run with the catalog in the OS file cache: the driver reads it
# once before sampling. --drop-file-cache adds samples that evict the catalog
# file with `dd iflag=nocache` (GNU coreutils) and confirm with `fincore`
# (util-linux) before each fresh BEAM. Code files stay cached in both modes.
#
# Reductions are system-wide (:erlang.statistics(:exact_reductions)), so code
# loading by the code server counts. Memory is the change in
# :erlang.memory(:total) after a garbage collection of the sampling process.
# The run exits 1 when any read returns a different row or revision.

defmodule CatalogStartupBench do
  @provider :openai
  @id "gpt-6.2-sol"
  @opts [match: :exact, with_revision: true]
  @readers 8
  @reads_per_reader 64
  @phase_order ~w(app_start first_lookup second_lookup load lookup_after_load identical_reload)

  # Worker: runs in a fresh BEAM and prints one JSON line.

  def worker(["first_lookup"]) do
    {boot_ms, _} = :erlang.statistics(:wall_clock)
    {_, start} = measure(fn -> {:ok, _} = Application.ensure_all_started(:llm_db) end)
    {row, first} = measure(&lookup!/0)
    {_, second} = measure(&lookup!/0)

    emit(%{
      boot_ms: boot_ms,
      phases: %{app_start: start, first_lookup: first, second_lookup: second},
      fingerprints: [fingerprint(row)],
      revision: revision(row)
    })
  end

  def worker(["load_lookup"]) do
    {boot_ms, _} = :erlang.statistics(:wall_clock)
    {_, start} = measure(fn -> {:ok, _} = Application.ensure_all_started(:llm_db) end)
    {:ok, load} = measure(&load!/0)
    {row, lookup} = measure(&lookup!/0)
    {:ok, reload} = measure(&load!/0)

    emit(%{
      boot_ms: boot_ms,
      phases: %{app_start: start, load: load, lookup_after_load: lookup, identical_reload: reload},
      fingerprints: [fingerprint(row)],
      revision: revision(row)
    })
  end

  def worker(["warm", reads]) do
    reads = String.to_integer(reads)
    {:ok, _} = Application.ensure_all_started(:llm_db)
    row = lookup!()
    {lazy, lazy_prints} = warm(reads)
    {:ok, _} = LLMDB.load([])
    {view, view_prints} = warm(reads)

    emit(%{
      phases: %{warm_lookup: lazy, warm_lookup_after_load: view},
      fingerprints: Enum.uniq([fingerprint(row) | lazy_prints ++ view_prints]),
      revision: revision(row)
    })
  end

  # Times `reads` sequential lookups. Then fingerprints every row from one
  # untimed reader and from eight concurrent readers.
  defp warm(reads) do
    {:ok, stats} = measure(fn -> Enum.each(1..reads, fn _ -> lookup!() end) end)
    read = fn _ -> Enum.map(1..@reads_per_reader, fn _ -> fingerprint(lookup!()) end) end

    concurrent =
      1..@readers
      |> Task.async_stream(read, max_concurrency: @readers)
      |> Enum.flat_map(fn {:ok, prints} -> prints end)

    per_read = Map.new(stats, fn {key, value} -> {key, value / reads} end)
    {Map.put(per_read, :reads, reads), Enum.uniq(read.(0) ++ concurrent)}
  end

  defp load! do
    {:ok, _snapshot} = LLMDB.load([])
    :ok
  end

  defp lookup! do
    {:ok, model, revision} = LLMDB.model(@provider, @id, @opts)
    {model, revision}
  end

  # Runs the phase in a child process. The system reduction count includes a
  # process only once it is scheduled out, so waiting for the child's exit makes
  # the count complete, and the memory change shows what the phase retains.
  defp measure(fun) do
    parent = self()
    :erlang.garbage_collect()
    memory = :erlang.memory(:total)
    {reductions, _} = :erlang.statistics(:exact_reductions)
    started = System.monotonic_time(:microsecond)
    {pid, ref} = spawn_monitor(fn -> send(parent, {self(), fun.()}) end)
    value = receive do: ({^pid, value} -> value)
    receive do: ({:DOWN, ^ref, :process, ^pid, :normal} -> :ok)
    elapsed = System.monotonic_time(:microsecond) - started
    {after_reductions, _} = :erlang.statistics(:exact_reductions)

    {value,
     %{
       us: elapsed,
       reductions: after_reductions - reductions,
       memory_bytes: :erlang.memory(:total) - memory
     }}
  end

  defp fingerprint(row) do
    :sha256
    |> :crypto.hash(:erlang.term_to_binary(row, [:deterministic]))
    |> Base.encode16(case: :lower)
    |> binary_part(0, 16)
  end

  defp revision({_model, revision}), do: revision.snapshot_id

  defp emit(result), do: IO.puts("SAMPLE " <> JSON.encode!(result))

  # Driver: runs under `mix run --no-start`.

  def main(argv) do
    {opts, _, invalid} =
      OptionParser.parse(argv,
        strict: [samples: :integer, reads: :integer, drop_file_cache: :boolean, json: :string]
      )

    if invalid != [], do: Mix.raise("unknown options: #{inspect(invalid)}")
    samples = Keyword.get(opts, :samples, 5)
    reads = Keyword.get(opts, :reads, 1000)
    Application.load(:llm_db)
    catalog = Application.app_dir(:llm_db, "priv/llm_db/catalog.cdb")
    File.read!(catalog)

    modes =
      if opts[:drop_file_cache],
        do: [warm_file_cache: false, empty_file_cache: true],
        else: [warm_file_cache: false]

    cold =
      for {mode, evict} <- modes, phase <- ~w(first_lookup load_lookup) do
        runs =
          for _ <- 1..samples do
            cached = cached_bytes(catalog, evict)
            Map.put(spawn_worker([phase]), "cached_bytes_before", cached)
          end

        %{"mode" => mode, "phase" => phase, "runs" => runs}
      end

    warm = spawn_worker(["warm", Integer.to_string(reads)])
    report = %{"meta" => meta(samples, reads, catalog), "cold" => cold, "warm" => warm}
    print(report)
    if path = opts[:json], do: File.write!(path, JSON.encode!(report))
    check_consistency!(cold, warm)
  end

  defp spawn_worker(args) do
    argv = Enum.flat_map(code_paths(), &["-pa", &1]) ++ [__ENV__.file, "--worker" | args]
    started = System.monotonic_time(:microsecond)
    {output, status} = System.cmd(System.find_executable("elixir"), argv, stderr_to_stdout: true)
    elapsed = System.monotonic_time(:microsecond) - started

    case {status, Regex.run(~r/^SAMPLE (.+)$/m, output)} do
      {0, [_, json]} -> Map.put(JSON.decode!(json), "process_us", elapsed)
      _ -> Mix.raise("worker #{Enum.join(args, " ")} exited #{status}:\n#{output}")
    end
  end

  defp code_paths do
    build = Mix.Project.build_path()

    for path <- :code.get_path(),
        path = List.to_string(path),
        String.starts_with?(path, build),
        do: path
  end

  # Optionally drops the file's pages from the OS cache, then returns the bytes
  # still cached, or nil without fincore.
  defp cached_bytes(file, evict) do
    if evict,
      do: {_, 0} = System.cmd("dd", ["if=#{file}", "iflag=nocache", "count=0", "status=none"])

    case System.find_executable("fincore") &&
           System.cmd("fincore", ["--bytes", "--noheadings", "-o", "RES", file]) do
      {bytes, 0} -> String.to_integer(String.trim(bytes))
      _ -> nil
    end
  end

  defp meta(samples, reads, catalog) do
    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"])
    {status, 0} = System.cmd("git", ["status", "--porcelain", "--untracked-files=no"])

    %{
      "revision" => String.trim(sha),
      "dirty" => status != "",
      "catalog_sha256" =>
        Base.encode16(Application.get_env(:llm_db, :catalog_sha256), case: :lower),
      "catalog_bytes" => File.stat!(catalog).size,
      "elixir" => System.version(),
      "otp" => System.otp_release(),
      "erts" => to_string(:erlang.system_info(:version)),
      "schedulers_online" => :erlang.system_info(:schedulers_online),
      "logical_processors" => :erlang.system_info(:logical_processors_available),
      "os" => :os.type() |> Tuple.to_list() |> Enum.join("/"),
      "mix_env" => to_string(Mix.env()),
      "lookup" => "LLMDB.model(#{inspect(@provider)}, #{inspect(@id)}, #{inspect(@opts)})",
      "worker" =>
        "elixir -pa <#{length(code_paths())} build ebins> bench/catalog_startup.exs --worker <phase>",
      "cold_samples_per_mode_and_phase" => samples,
      "warm_reads" => reads,
      "concurrent_reads" => "#{@readers} readers x #{@reads_per_reader}"
    }
  end

  defp print(%{"meta" => meta, "cold" => cold, "warm" => warm}) do
    IO.puts("Catalog startup benchmark")
    for {key, value} <- Enum.sort(meta), do: IO.puts("  #{key}: #{value}")
    IO.puts("  catalog_revision: #{warm["revision"]}\n")
    IO.puts("Cold phases (median, min-max across fresh BEAMs)")

    for %{"mode" => mode, "phase" => phase, "runs" => runs} <- cold do
      cached = runs |> Enum.map(& &1["cached_bytes_before"]) |> Enum.uniq()

      IO.puts(
        "  #{mode} / #{phase} (n=#{length(runs)}, catalog bytes cached before: #{inspect(cached)})"
      )

      row("process (spawn to exit)", Enum.map(runs, &%{"us" => &1["process_us"]}))
      row("BEAM start to script", Enum.map(runs, &%{"us" => &1["boot_ms"] * 1000}))

      for name <- @phase_order,
          Map.has_key?(hd(runs)["phases"], name),
          do: row(name, Enum.map(runs, & &1["phases"][name]))
    end

    IO.puts("\nWarm phases (mean per read, one BEAM)")

    for {name, stats} <- Enum.sort(warm["phases"]) do
      IO.puts(
        "  #{String.pad_trailing(name, 26)} #{fmt(stats["us"])} us  " <>
          "#{round(stats["reductions"])} reductions  #{round(stats["memory_bytes"])} B  (#{stats["reads"]} reads)"
      )
    end
  end

  defp row(name, stats) do
    ms = Enum.map(stats, &(&1["us"] / 1000))

    line =
      "    #{String.pad_trailing(name, 24)} #{fmt(median(ms))} ms (#{fmt(Enum.min(ms))}-#{fmt(Enum.max(ms))})"

    if Map.has_key?(hd(stats), "reductions") do
      reductions = median(Enum.map(stats, & &1["reductions"]))
      mb = median(Enum.map(stats, & &1["memory_bytes"])) / 1_048_576
      IO.puts("#{line}  #{round(reductions)} reductions  #{fmt(mb)} MB")
    else
      IO.puts(line)
    end
  end

  defp median(values) do
    sorted = Enum.sort(values)
    Enum.at(sorted, div(length(sorted), 2))
  end

  defp fmt(number), do: :erlang.float_to_binary(number / 1, decimals: 2)

  defp check_consistency!(cold, warm) do
    runs = Enum.flat_map(cold, & &1["runs"]) ++ [warm]
    prints = runs |> Enum.flat_map(& &1["fingerprints"]) |> Enum.uniq()
    revisions = runs |> Enum.map(& &1["revision"]) |> Enum.uniq()

    if length(prints) == 1 and length(revisions) == 1 do
      IO.puts(
        "\nConsistency: every read in #{length(runs)} BEAMs, single and concurrent, before and " <>
          "after LLMDB.load/1, returned row #{hd(prints)} and revision #{hd(revisions)}"
      )
    else
      IO.puts("\nConsistency FAILED: rows #{inspect(prints)}, revisions #{inspect(revisions)}")
      System.halt(1)
    end
  end
end

case System.argv() do
  ["--worker" | args] -> CatalogStartupBench.worker(args)
  argv -> CatalogStartupBench.main(argv)
end
