defmodule LLMDB.Store do
  @moduledoc """
  Compatibility facade for catalog storage and queries.

  Use `LLMDB` query and load functions. Raw store access has no
  backwards-compatibility guarantee.
  """

  alias LLMDB.Catalog

  defdelegate get(), to: Catalog
  defdelegate snapshot(), to: Catalog
  defdelegate epoch(), to: Catalog
  defdelegate last_opts(), to: Catalog
  defdelegate put!(snapshot, opts), to: Catalog
  defdelegate clear!(), to: Catalog

  defdelegate providers(), to: Catalog, as: :provider_structs
  defdelegate providers(catalog), to: Catalog, as: :provider_structs
  defdelegate provider(provider_id), to: Catalog, as: :provider_struct
  defdelegate models(provider_id), to: Catalog, as: :model_structs
  defdelegate models(catalog, provider_id), to: Catalog, as: :model_structs
  defdelegate model(provider_id, model_id), to: Catalog, as: :model_struct
  defdelegate model(catalog, provider_id, model_id), to: Catalog, as: :model_struct
end
