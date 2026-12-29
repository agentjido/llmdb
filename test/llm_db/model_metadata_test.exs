defmodule LLMDB.ModelMetadataTest do
  use ExUnit.Case, async: false

  alias LLMDB.ModelMetadata

  @spec_id {:openrouter, "openai/gpt-3.5-turbo-0613"}

  test "fetches only the requested canonical definition" do
    definition = File.read!(Path.expand("../fixtures/model-definition.json", __DIR__))

    with_server(
      fn socket, path ->
        assert path == "/api/v1/models/openrouter/example/new-model?format=definition"
        send_response(socket, "200 OK", definition)
      end,
      fn url ->
        assert {:ok, %LLMDB.Model{provider_model_id: "example/new-model-2026-12"}, _, ^definition} =
                 ModelMetadata.fetch_definition("openrouter:example/new-model", [], url)
      end
    )

    with_response("200 OK", definition, fn url ->
      assert {:error, :unexpected_offer_identity} =
               ModelMetadata.fetch_definition(@spec_id, [], url)
    end)
  end

  test "validates display metadata and drops remote execution fields" do
    body =
      envelope(%{
        id: "openai/gpt-3.5-turbo-0613",
        provider: "openrouter",
        provider_model_id: "provider-routed-id",
        modalities: %{input: ["text"]},
        base_url: "https://example.invalid",
        execution: %{text: "invalid"},
        extra: %{secret: "invalid"}
      })

    with_server(
      fn socket, path ->
        assert path == "/api/v1/models/openrouter/openai/gpt-3.5-turbo-0613"
        send_response(socket, "200 OK", body)
      end,
      fn url ->
        assert {:ok,
                %LLMDB.Model{
                  provider: :openrouter,
                  provider_model_id: nil,
                  modalities: %{input: [:text]},
                  base_url: nil,
                  execution: nil,
                  extra: nil
                }} = ModelMetadata.fetch(@spec_id, [], url)
      end
    )
  end

  test "rejects mismatched identity and unsupported documents" do
    with_response("200 OK", envelope(%{id: "other", provider: "openrouter"}), fn url ->
      assert {:error, :invalid_model_metadata} = ModelMetadata.fetch(@spec_id, [], url)
    end)

    with_response("200 OK", ~s({"schema_version":2}), fn url ->
      assert {:error, :invalid_model_metadata} = ModelMetadata.fetch(@spec_id, [], url)
    end)

    assert {:error, :unknown_provider} = LLMDB.fetch_model({:not_a_catalog_provider, "x"})
  end

  test "parses a known string spec without reading or updating the local catalog" do
    LLMDB.PackagedLookup.clear()
    refute :persistent_term.get({LLMDB.PackagedLookup, :catalog}, nil)
    id = "openai/gpt-3.5-turbo-0613"
    body = envelope(%{id: id, provider: "openrouter"})

    with_response("200 OK", body, fn url ->
      assert {:ok, %LLMDB.Model{id: ^id}} = ModelMetadata.fetch("openrouter:" <> id, [], url)
    end)

    refute :persistent_term.get({LLMDB.PackagedLookup, :catalog}, nil)
  end

  test "rejects a response above 64 KiB before the server finishes sending it" do
    body = envelope(%{id: "openai/gpt-3.5-turbo-0613", provider: "openrouter"})
    padded = body <> String.duplicate(" ", 65_536 - byte_size(body))

    with_response("200 OK", padded, fn url ->
      assert {:ok, %LLMDB.Model{provider: :openrouter}} = ModelMetadata.fetch(@spec_id, [], url)
    end)

    with_server(
      fn socket, _path ->
        :ok =
          :gen_tcp.send(socket, [
            "HTTP/1.1 200 OK\r\ntransfer-encoding: chunked\r\n\r\n",
            "10000\r\n",
            padded,
            "\r\n",
            "1\r\n \r\n"
          ])

        assert {:error, :closed} = :gen_tcp.recv(socket, 0, 2_000)
      end,
      fn url ->
        assert {:error, :response_too_large} =
                 ModelMetadata.fetch(@spec_id, [timeout: 1_000], url)
      end
    )
  end

  test "reports response statuses without redirects or retries" do
    with_response("404 Not Found", "", fn url ->
      assert {:error, :not_found} = ModelMetadata.fetch(@spec_id, [], url)
    end)

    with_server(
      fn socket, _path ->
        send_response(socket, "302 Found", "", "location: /redirected\r\n")
      end,
      fn url ->
        assert {:error, {:unexpected_status, 302}} = ModelMetadata.fetch(@spec_id, [], url)
      end
    )

    with_response("503 Service Unavailable", "", fn url ->
      assert {:error, {:unexpected_status, 503}} = ModelMetadata.fetch(@spec_id, [], url)
    end)
  end

  test "keeps the complete request within the deadline" do
    with_server(
      fn socket, _path ->
        :ok = :gen_tcp.send(socket, "HTTP/1.1 200 OK\r\ncontent-length: 7\r\n\r\n ")

        # Keep each read shorter than the deadline until the client closes the connection.
        Enum.reduce_while(1..6, :ok, fn _, :ok ->
          with {:error, :timeout} <- :gen_tcp.recv(socket, 0, 50),
               :ok <- :gen_tcp.send(socket, " ") do
            {:cont, :ok}
          else
            _closed -> {:halt, :ok}
          end
        end)
      end,
      fn url ->
        assert {:error, :timeout} = ModelMetadata.fetch(@spec_id, [timeout: 200], url)
      end
    )
  end

  defp with_response(status, body, request) do
    with_server(fn socket, _path -> send_response(socket, status, body) end, request)
  end

  defp send_response(socket, status, body, headers \\ "") do
    :ok =
      :gen_tcp.send(socket, [
        "HTTP/1.1 ",
        status,
        "\r\n",
        "content-type: application/json\r\nconnection: close\r\n",
        headers,
        "content-length: ",
        Integer.to_string(byte_size(body)),
        "\r\n\r\n",
        body
      ])
  end

  defp with_server(reply, request) do
    {:ok, listener} =
      :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])

    {:ok, port} = :inet.port(listener)

    worker =
      Task.async(fn ->
        {:ok, socket} = :gen_tcp.accept(listener, 2_000)

        try do
          case :gen_tcp.recv(socket, 0, 2_000) do
            {:ok, {:http_request, :GET, {:abs_path, path}, _version}} ->
              read_headers(socket)
              reply.(socket, path)

            {:error, :closed} ->
              :ok
          end
        after
          :gen_tcp.close(socket)
        end
      end)

    try do
      request.("http://127.0.0.1:#{port}/api/v1/models")
    after
      Task.await(worker)
      :gen_tcp.close(listener)
    end
  end

  defp read_headers(socket) do
    case :gen_tcp.recv(socket, 0, 2_000) do
      {:ok, :http_eoh} -> :inet.setopts(socket, packet: :raw)
      {:ok, {:http_header, _, _, _, _}} -> read_headers(socket)
    end
  end

  defp envelope(model) do
    Jason.encode!(%{schema_version: 1, snapshot_id: String.duplicate("a", 64), model: model})
  end
end
