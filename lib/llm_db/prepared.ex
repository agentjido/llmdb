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
  # the size and the SHA-256 they were prepared from, and the code is the code
  # that prepared them. Each model file is checked against the manifest's
  # SHA-256 as it is read. These checks say whether the files are the packaged
  # file's, which no integrity policy decides: `integrity_policy` is about a
  # snapshot that disagrees with its own ID, and the files are only ever
  # prepared from one that agrees. Anything else, a missing directory or a
  # manifest without a field included, and the loader reads the snapshot
  # itself. The structs are those the loader builds from the snapshot, so a
  # catalog loaded from them is the catalog loaded without them: a snapshot
  # whose models don't each sit under the provider they name, in the loader's
  # order, isn't prepared at all, since one file per provider can't keep it.
  #
  # `config :llm_db, prepared: false` neither writes nor reads them.

  alias LLMDB.{Loader, Model, Packaged, Provider}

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
    case open(dir, version) do
      {:ok, manifest} -> Enum.all?(manifest.models, &file?(dir, &1))
      :error -> false
    end
  end

  # A model file that has gone or changed leaves the manifest standing: the
  # directory is prepared again, not read around at every load.
  defp file?(dir, {_provider, {name, sha256}}) do
    match?({:ok, _bytes}, read_file(dir, name, sha256))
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
      grouped = Enum.map(providers, &{&1.id, Map.get(by_provider, &1.id, [])})

      if Enum.flat_map(grouped, &elem(&1, 1)) == models do
        write(dir, version, content, {providers, grouped, generated_at, snapshot_id})
      else
        {:error, :models_outside_their_provider}
      end
    end
  end

  defp write(dir, version, content, {providers, grouped, generated_at, snapshot_id}) do
    files =
      grouped
      |> Enum.with_index()
      |> Enum.map(fn {{id, models}, index} ->
        {id, "#{index}.etf", :erlang.term_to_binary(models, [:compressed])}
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
  The manifest of `dir`, when its files are current: prepared in this format
  by this version and code, whole, and from the packaged file as it is now.
  """
  @spec open(Path.t(), String.t()) :: {:ok, manifest()} | :error
  def open(dir \\ dir(), version \\ version()) do
    Enum.each(@atom_modules, &Code.ensure_loaded!/1)

    with {:ok, bytes} <- File.read(Path.join(dir, @manifest)),
         {:ok, manifest} <- decode(bytes),
         true <- manifest?(manifest, version),
         true <- source_unchanged?(manifest.source) do
      {:ok, manifest}
    else
      _other -> :error
    end
  end

  # Every field a reader uses, in the shape it uses it in: a manifest that
  # decodes but lacks one is not current, and is prepared again. Nor is one
  # the check itself can't walk, such as a list that doesn't end.
  defp manifest?(manifest, version) do
    shape?(manifest, version)
  rescue
    _error -> false
  end

  defp shape?(
         %{
           format: @format,
           version: version,
           builders: @builders,
           source: %{sha256: sha256, size: size, generated_at: generated_at, snapshot_id: id},
           providers: providers,
           models: models
         },
         version
       )
       when is_binary(sha256) and is_integer(size) and is_list(providers) and is_map(models) do
    (is_nil(generated_at) or is_binary(generated_at)) and (is_nil(id) or is_binary(id)) and
      Enum.all?(providers, &is_struct(&1, Provider)) and
      Enum.all?(providers, &model_file?(models, &1.id))
  end

  defp shape?(_manifest, _version), do: false

  defp model_file?(models, provider) do
    case Map.get(models, provider) do
      {name, sha256} when is_binary(name) and is_binary(sha256) ->
        Regex.match?(@model_file_pattern, name)

      _other ->
        false
    end
  end

  defp source_unchanged?(source) do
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
  @spec models(manifest(), Path.t(), atom()) :: {:ok, [Model.t()]} | :error
  def models(manifest, dir \\ dir(), provider) do
    with {:ok, {name, sha256}} <- Map.fetch(manifest.models, provider),
         {:ok, bytes} <- read_file(dir, name, sha256),
         {:ok, models} when is_list(models) <- decode(bytes) do
      {:ok, models}
    else
      _other -> :error
    end
  end

  defp read_file(dir, name, sha256) do
    with true <- is_binary(name) and Regex.match?(@model_file_pattern, name),
         {:ok, bytes} <- File.read(Path.join(dir, name)),
         true <- :crypto.hash(:sha256, bytes) == sha256 do
      {:ok, bytes}
    else
      _other -> :error
    end
  end

  # `:safe` refuses a term that would make a new atom: every atom in a prepared
  # struct is one the code already has, once the modules that name them are
  # loaded (done by `open/2`).
  defp decode(bytes) do
    {:ok, :erlang.binary_to_term(bytes, [:safe])}
  rescue
    ArgumentError -> :error
  end
end
