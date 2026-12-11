Code.require_file("../maintainer/build_catalog.exs", __DIR__)

LLMDB.Test.GitHistoryFixture.clear_environment()

ExUnit.start(capture_log: true, exclude: [:external])
