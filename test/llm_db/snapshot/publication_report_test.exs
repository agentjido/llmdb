defmodule LLMDB.Snapshot.PublicationReportTest do
  use ExUnit.Case, async: false

  alias LLMDB.Snapshot.Builder
  alias Mix.Tasks.LlmDb.Snapshot.Publish

  defmodule FixtureSource do
    @behaviour LLMDB.Source

    @impl true
    def load(%{id: id}) do
      {:ok, %{"openai" => %{id: :openai, models: [%{id: id, provider: :openai}]}}}
    end
  end

  setup do
    dir = Path.join(System.tmp_dir!(), "llmdb-publication-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)

    previous_req_options = Req.default_options()
    previous_sources = Application.fetch_env(:llm_db, :sources)
    previous_path = System.fetch_env!("PATH")

    gh = Path.join(dir, "gh")
    File.write!(gh, "#!/bin/sh\ntouch \"${0}.called\"\nexit 1\n")
    File.chmod!(gh, 0o755)
    System.put_env("PATH", dir <> ":" <> previous_path)
    Application.put_env(:llm_db, :sources, [{FixtureSource, %{id: "candidate-offer"}}])

    on_exit(fn ->
      File.rm_rf!(dir)
      Req.default_options(previous_req_options)
      System.put_env("PATH", previous_path)

      case previous_sources do
        {:ok, previous} -> Application.put_env(:llm_db, :sources, previous)
        :error -> Application.delete_env(:llm_db, :sources)
      end
    end)

    {:ok, parent} = Builder.build(sources: [{FixtureSource, %{id: "parent-offer"}}])

    %{
      args: ["--report", Path.join(dir, "report.json"), "--cache-dir", Path.join(dir, "cache")],
      parent: parent,
      gh_marker: gh <> ".called"
    }
  end

  test "reports changes from the published snapshot before enforcing the checkout match", ctx do
    stub_published_snapshot(ctx.parent.snapshot_id, ctx.parent.snapshot)

    assert_raise Mix.Error, ~r/does not match the committed packaged snapshot/, fn ->
      Publish.run(ctx.args)
    end

    assert %{
             "baseline_snapshot_id" => parent_id,
             "changes" => %{
               "additions" => [%{"provider" => "openai", "id" => "candidate-offer"}],
               "removals" => [
                 %{"provider" => "openai", "id" => "parent-offer", "reason" => "source_absence"}
               ]
             }
           } = build_report(ctx.args)

    assert parent_id == ctx.parent.snapshot_id
    refute File.exists?(ctx.gh_marker)
  end

  test "a published snapshot with a different ID blocks publication", ctx do
    {:ok, other} = Builder.build()
    stub_published_snapshot(ctx.parent.snapshot_id, other.snapshot)

    assert_raise Mix.Error, ~r/publication_baseline_fetch_failed.*snapshot_id_mismatch/, fn ->
      Publish.run(ctx.args)
    end

    assert %{"status" => "blocked", "error" => reason} = build_report(ctx.args)
    assert reason =~ ctx.parent.snapshot_id
    assert reason =~ other.snapshot_id
    refute File.exists?(ctx.gh_marker)
  end

  defp build_report(["--report", path | _]), do: path |> File.read!() |> Jason.decode!()

  defp stub_published_snapshot(id, snapshot) do
    plug = fn conn ->
      case conn.request_path do
        "/repos/agentjido/llmdb/releases" ->
          Req.Test.json(conn, [
            %{
              "tag_name" => "catalog-index-0001",
              "assets" => [
                %{
                  "name" => "snapshot-index-0001.json",
                  "browser_download_url" => "https://example.test/snapshot-index.json"
                },
                %{
                  "name" => "latest-0001.json",
                  "browser_download_url" => "https://example.test/latest.json"
                }
              ]
            }
          ])

        "/snapshot-index.json" ->
          Req.Test.json(conn, %{
            "snapshots" => [
              %{"snapshot_id" => id, "snapshot_url" => "https://example.test/snapshot.json"}
            ]
          })

        "/snapshot.json" ->
          Req.Test.json(conn, snapshot)
      end
    end

    Req.default_options(plug: plug)
  end
end
