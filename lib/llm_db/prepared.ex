defmodule LLMDB.Prepared do
  @moduledoc false

  # The packaged snapshot's structs, prepared once per build.
  #
  # Loading the packaged snapshot decodes its JSON, checks it against its
  # snapshot ID and validates every provider and model into structs: the same
  # work, on the same bytes, with the same code, at every boot. The
  # `llm_db_prepared` compiler does it once when the library is compiled and
  # writes the result here, in the application's own `priv` directory, where a
  # release carries it:
  #
  #   * `manifest.etf`: what the files were prepared from and by (the packaged
  #     file's size and SHA-256, the library's version and a hash of the sources
  #     that build the structs), every provider's struct, and each
  #     provider's model file with its SHA-256;
  #   * one file per provider: its models' structs, in the order the loader
  #     lists them, in the external term format.
  #
  # A load uses them only while they are current: the packaged file still has
  # the size and (unless `integrity_policy: :off`) the SHA-256 they were
  # prepared from, and the code is the code that prepared them. Each model
  # file is checked against the manifest's SHA-256 as it is read. Anything
  # else, a missing directory included, and the loader reads the snapshot
  # itself. The structs are those the loader builds from the snapshot, so a
  # catalog loaded from them is the catalog loaded without them.
  #
  # `config :llm_db, prepared: false` neither writes nor reads them.

  alias LLMDB.{Loader, Model, Packaged, Provider, Snapshot}

  alias LLMDB.Generated.{ProviderRegistry, ValidModalities}
  alias LLMDB.Schema.Pricing, as: PricingSchema

  @format 1
  @manifest "manifest.etf"
  @hash_chunk_bytes 65_536
  @model_file_pattern ~r/^\d+\.etf$/

  # The code that decides what the structs are, by its source: files prepared
  # by other code are not current. A hash of the sources is the same in every
  # build environment, which share one `priv` directory in development.
  @builder_sources ~w(
                     loader.ex model.ex provider.ex schema/pricing.ex snapshot.ex
                     snapshot/slices.ex generated/provider_registry.ex
                     generated/valid_modalities.ex
                   )
                   |> Enum.map(&Path.join(__DIR__, &1))

  for source <- @builder_sources, do: @external_resource(source)

  @builders @builder_sources
            |> Enum.map(&File.read!/1)
            |> then(&:crypto.hash(:sha256, &1))

  # Every atom in a prepared struct is one of these modules': a provider id, a
  # struct or snapshot key, a modality.
  @atom_modules [Loader, Model, PricingSchema, Provider, ProviderRegistry, ValidModalities]

  @type manifest :: %{
          format: pos_integer(),
          version: String.t(),
          builders: binary(),
          source: %{
            sha256: binary(),
            size: non_neg_integer(),
            generated_at: String.t() | nil,
            snapshot_id: String.t() | nil
          },
          providers: [Provider.t()],
          models: %{optional(atom()) => {String.t(), binary()}}
        }

  @doc "Whether prepared structs are written and read at all."
  @spec enabled?() :: boolean()
  def enabled? do
    Application.get_env(:llm_db, :prepared, true) == true and
      not Application.get_env(:llm_db, :compile_embed, false)
  end

  @doc "Where the prepared files live: in the application's `priv`, beside the packaged snapshot."
  @spec dir() :: Path.t()
  def dir do
    Application.get_env(:llm_db, :prepared_dir) ||
      Application.app_dir(:llm_db, "priv/llm_db/prepared")
  end

  @doc "The library version the running code reports."
  @spec version() :: String.t()
  def version, do: to_string(Application.spec(:llm_db, :vsn))

  @doc """
  Whether `dir` holds files prepared from the packaged snapshot as it is now,
  by this code.
  """
  @spec current?(Path.t(), String.t()) :: boolean()
  def current?(dir \\ dir(), version \\ version()) do
    match?({:ok, _manifest}, open(dir, version, :strict))
  end

  @doc """
  Reads and checks the packaged snapshot and writes its structs to `dir`.
  Nothing is written unless the snapshot loads under the strict integrity
  policy.
  """
  @spec build(Path.t(), String.t()) :: :ok | {:error, term()}
  def build(dir \\ dir(), version \\ version()) do
    with {:ok, content, {providers, models, generated_at, snapshot_id}} <-
           Loader.__read_packaged__() do
      by_provider = Enum.group_by(models, & &1.provider)

      files =
        providers
        |> Enum.with_index()
        |> Enum.map(fn {provider, index} ->
          bytes = :erlang.term_to_binary(Map.get(by_provider, provider.id, []), [:compressed])
          {provider.id, "#{index}.etf", bytes}
        end)

      manifest = %{
        format: @format,
        version: version,
        builders: @builders,
        source: %{
          sha256: :crypto.hash(:sha256, content),
          size: byte_size(content),
          generated_at: generated_at,
          snapshot_id: snapshot_id
        },
        providers: providers,
        models:
          Map.new(files, fn {id, name, bytes} -> {id, {name, :crypto.hash(:sha256, bytes)}} end)
      }

      write(dir, manifest, files)
    end
  end

  # The manifest goes last and by rename, so a directory half written is one
  # without a manifest for its files.
  defp write(dir, manifest, files) do
    with {:ok, _removed} <- File.rm_rf(dir),
         :ok <- File.mkdir_p(dir),
         :ok <- write_files(dir, files),
         :ok <- File.write(Path.join(dir, @manifest <> ".tmp"), :erlang.term_to_binary(manifest)) do
      File.rename(Path.join(dir, @manifest <> ".tmp"), Path.join(dir, @manifest))
    else
      {:error, reason, _path} -> {:error, reason}
      {:error, reason} -> {:error, reason}
    end
  end

  defp write_files(dir, files) do
    Enum.reduce_while(files, :ok, fn {_id, name, bytes}, :ok ->
      case File.write(Path.join(dir, name), bytes) do
        :ok -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  @doc """
  The manifest of `dir`, when its files are current. `policy` is the
  integrity policy: all but `:off` compare the packaged file's SHA-256 with
  the one the files were prepared from.
  """
  @spec open(Path.t(), String.t(), Snapshot.integrity_policy()) :: {:ok, manifest()} | :error
  def open(dir \\ dir(), version \\ version(), policy) do
    Enum.each(@atom_modules, &Code.ensure_loaded!/1)

    with {:ok, bytes} <- File.read(Path.join(dir, @manifest)),
         {:ok, %{format: @format, version: ^version} = manifest} <- decode(bytes),
         true <- manifest.builders == @builders,
         true <- source_unchanged?(manifest.source, policy) do
      {:ok, manifest}
    else
      _other -> :error
    end
  end

  defp source_unchanged?(source, :off) do
    match?({:ok, %{size: size}} when size == source.size, File.stat(Packaged.snapshot_path()))
  end

  defp source_unchanged?(source, _policy) do
    path = Packaged.snapshot_path()

    with {:ok, %{size: size}} when size == source.size <- File.stat(path),
         {:ok, sha256} <- stream_sha256(path) do
      sha256 == source.sha256
    else
      _other -> false
    end
  end

  defp stream_sha256(path) do
    hash =
      path
      |> File.stream!(@hash_chunk_bytes)
      |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
      |> :crypto.hash_final()

    {:ok, hash}
  rescue
    File.Error -> :error
  end

  @doc "One provider's models, as the loader lists them; `:error` unless the file is the manifest's."
  @spec models(manifest(), Path.t(), atom(), Snapshot.integrity_policy()) ::
          {:ok, [Model.t()]} | :error
  def models(manifest, dir \\ dir(), provider, policy) do
    with {:ok, {name, sha256}} <- Map.fetch(manifest.models, provider),
         true <- is_binary(name) and Regex.match?(@model_file_pattern, name),
         {:ok, bytes} <- File.read(Path.join(dir, name)),
         true <- policy == :off or :crypto.hash(:sha256, bytes) == sha256,
         {:ok, models} when is_list(models) <- decode(bytes) do
      {:ok, models}
    else
      _other -> :error
    end
  end

  # `:safe` refuses a term that would make a new atom: every atom in a prepared
  # struct is one the code already has, once the modules that name them are
  # loaded (done by `open/3`).
  defp decode(bytes) do
    {:ok, :erlang.binary_to_term(bytes, [:safe])}
  rescue
    ArgumentError -> :error
  end
end
