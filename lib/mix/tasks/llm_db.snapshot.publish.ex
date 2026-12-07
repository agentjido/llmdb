defmodule Mix.Tasks.LlmDb.Snapshot.Publish do
  use Mix.Task

  @shortdoc "Publish a canonical snapshot to GitHub Releases"

  @moduledoc """
  Builds and publishes a canonical snapshot to GitHub Releases.

  This creates or repairs the immutable snapshot release for the current
  `snapshot_id`. It also publishes `latest.json` and `snapshot-index.json` to
  one immutable `catalog-index-<generation>` release.

  Use `--report PATH` to set the location of the publication report. The
  default is `publication-report.json` in the snapshot build directory.
  """

  @impl Mix.Task
  def run(args),
    do:
      LLMDB.MixTask.run_checkout!(
        "llm_db.snapshot.publish",
        LLMDB.Maintenance.Commands.SnapshotPublish,
        args
      )
end
