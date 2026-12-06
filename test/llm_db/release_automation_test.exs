defmodule LLMDB.ReleaseAutomationTest do
  use ExUnit.Case, async: true

  @workflow_path ".github/workflows/release.yml"
  @integration_workflow_path ".github/workflows/integrate-snapshot.yml"
  @metadata_workflow_path ".github/workflows/build-metadata.yml"
  @ci_workflow_path ".github/workflows/ci.yml"
  @config_path "config/config.exs"
  @changelog_path "CHANGELOG.md"

  test "publishing starts in a new run at the exact release tag" do
    workflow = File.read!(@workflow_path)

    assert workflow =~ "publish_tag:"
    assert workflow =~ ~s(--ref "$RELEASE_VERSION")
    assert workflow =~ ~s(GITHUB_REF" != "refs/tags/$RELEASE_VERSION)
    assert workflow =~ ~s(GITHUB_SHA" != "$RELEASE_SHA)
    assert workflow =~ "gh run watch"
    refute workflow =~ "repository_dispatch:"
    refute workflow =~ "needs.prepare.outputs"
  end

  test "release preparation is serialized and pushes atomically" do
    workflow = File.read!(@workflow_path)

    assert workflow =~ "group: release-"
    assert workflow =~ "cancel-in-progress: false"
    assert workflow =~ "git push --atomic origin"
    assert workflow =~ "Tests can be skipped only during a dry run."
    refute workflow =~ "git push origin main\n"
  end

  test "publishing can recover an existing immutable release" do
    workflow = File.read!(@workflow_path)

    assert workflow =~ "Hex package $RELEASE_VERSION exists"
    assert workflow =~ "mix hex.publish docs --yes"
    assert workflow =~ ~s(npm view "@agentjido/llmdb@$RELEASE_VERSION")
    assert workflow =~ ~s(gh release view "$RELEASE_VERSION")
  end

  test "publishing verifies public registries and runtimes" do
    workflow = File.read!(@workflow_path)

    assert workflow =~ "verify_release:"
    assert workflow =~ "npm audit signatures --include-attestations"
    assert workflow =~ "verify-npm-provenance.mjs"
    assert workflow =~ "https://hexdocs.pm/llm_db/$RELEASE_VERSION/LLMDB.html"
    assert workflow =~ ~s(node: ["22.14", "24"])
  end

  test "Hex preparation, publication, and verification use the matching lookup index" do
    [prepare, publish_hex, verification] =
      @workflow_path
      |> File.read!()
      |> String.split(["\n  publish_hex:\n", "\n  verify_release:\n"])

    build_index =
      "node .github/workflows/scripts/build-lookup-index.mjs priv/llm_db/snapshot.json priv/llm_db/catalog-lookup.cdb"

    {prepare_index, _} = :binary.match(prepare, build_index)
    {prepare_package, _} = :binary.match(prepare, "mix hex.build")
    assert prepare_index < prepare_package

    {verify_source, _} = :binary.match(publish_hex, "mix llm_db.build --check --install-source")
    {publish_index, _} = :binary.match(publish_hex, build_index)
    {publish_package, _} = :binary.match(publish_hex, "mix hex.publish --yes")
    assert verify_source < publish_index
    assert publish_index < publish_package

    assert verification =~ "Verify published Hex catalog bytes"
    assert verification =~ "priv/llm_db/snapshot.json | cmp priv/llm_db/snapshot.json -"

    assert verification =~
             ~s(priv/llm_db/catalog-lookup.cdb | cmp "$QA_DIRECTORY/catalog-lookup.cdb" -)
  end

  test "all workflow actions use immutable commits" do
    uses =
      Path.wildcard(".github/workflows/*.yml")
      |> Enum.flat_map(fn path ->
        path
        |> File.read!()
        |> then(&Regex.scan(~r/uses:\s+[^@\s]+@([^\s#]+)/, &1, capture: :all_but_first))
      end)
      |> List.flatten()

    assert uses != []
    assert Enum.all?(uses, &Regex.match?(~r/^[a-f0-9]{40}$/, &1))

    ci = File.read!(".github/workflows/ci.yml")
    assert ci =~ "actionlint/cmd/actionlint@v1.7.12"
    assert ci =~ "zizmor==1.29.0"
  end

  test "serialized main automation owns generated snapshot integration" do
    integration = File.read!(@integration_workflow_path)
    ci = File.read!(@ci_workflow_path)

    assert integration =~ "group: llm-metadata"
    assert integration =~ "cancel-in-progress: false"
    assert integration =~ "git rebase origin/main"
    assert integration =~ "mix llm_db.build --check --install-source"
    assert integration =~ "mix catalog.verify"
    assert integration =~ "git add priv/llm_db/snapshot.json"
    assert integration =~ "mix llm_db.snapshot.publish"
    assert integration =~ "mix llm_db.history.rebuild --publish"

    assert ci =~ "snapshot.json is owned by serialized main integration automation"
    assert ci =~ "mix catalog.verify"
    assert ci =~ "verify_consumer_builds.sh"
  end

  test "snapshot publication records the exact source commit" do
    task = File.read!("lib/mix/tasks/llm_db.snapshot.publish.ex")

    assert task =~ ~S|put_in(artifact, [:metadata, "source_commit"], source_commit!())|
    assert task =~ ~S|System.cmd("git", ["status", "--porcelain"|
    assert task =~ ~S|System.cmd("git", ["rev-parse", "HEAD"]|
  end

  test "metadata automation checks the NPM package before commits and publication" do
    for path <- [@metadata_workflow_path, @integration_workflow_path] do
      workflow = File.read!(path)

      assert workflow =~ "uses: actions/setup-node@"
      assert workflow =~ ~s(node-version: "24")
      {install, _} = :binary.match(workflow, "npm ci")
      {check, _} = :binary.match(workflow, "npm run npm:check")
      {commit, _} = :binary.match(workflow, "git add ")
      {publish, _} = :binary.match(workflow, "mix llm_db.snapshot.publish")

      assert install < check
      assert check < commit
      assert check < publish
    end

    integration = File.read!(@integration_workflow_path)
    {rebase, _} = :binary.match(integration, "git rebase origin/main")
    {install, _} = :binary.match(integration, "npm ci")
    assert rebase < install
  end

  test "metadata publication downloads and verifies the published history bundle" do
    for path <- [@metadata_workflow_path, @integration_workflow_path] do
      workflow = File.read!(path)

      {publish, _} = :binary.match(workflow, "mix llm_db.history.rebuild --publish")
      {check, _} = :binary.match(workflow, "mix llm_db.history.check\n")

      {sync, _} =
        :binary.match(
          workflow,
          ~s(mix llm_db.history.sync --output-dir "$RUNNER_TEMP/published-history")
        )

      {check_download, _} =
        :binary.match(
          workflow,
          ~s(mix llm_db.history.check --output-dir "$RUNNER_TEMP/published-history")
        )

      assert publish < check
      assert check < sync
      assert sync < check_download
      refute workflow =~ "mix llm_db.history.check --allow-missing"

      {build_sqlite, _} = :binary.match(workflow, "scripts/build_sqlite_catalog.sh")
      {upload_sqlite, _} = :binary.match(workflow, "name: catalog-sqlite\n")

      assert check_download < build_sqlite
      assert build_sqlite < upload_sqlite
    end
  end

  test "git_ops reads the previous version from the changelog" do
    config = File.read!(@config_path)

    assert config =~ ~s(version_source: {:file, "CHANGELOG.md")
    assert config =~ ~S|~r/^## \[(\d{4}\.\d+\.\d+)\]/m|
    refute config =~ "version_source: :tags"
  end

  test "changelog links compare different tags in the current repository" do
    changelog = File.read!(@changelog_path)

    links =
      Regex.scan(
        ~r/^## \[(?<version>\d{4}\.\d+\.\d+)\]\(https:\/\/github\.com\/agentjido\/llmdb\/compare\/(?<from>.+?)\.\.\.(?<to>[^)]+)\)/m,
        changelog,
        capture: :all_names
      )

    assert links != []

    Enum.each(links, fn [from, to, version] ->
      assert to == version
      refute from == to
    end)

    refute changelog =~ "github.com/agentjido/llm_db/compare/"
  end
end
