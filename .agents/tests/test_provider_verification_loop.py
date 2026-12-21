"""Audit-safety tests for the verify-llm-metadata batch helper, with a stub worker."""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

LOOP = (Path(__file__).resolve().parents[1]
        / "skills/verify-llm-metadata/scripts/provider_verification_loop.py")


class ProviderLoopTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.repo = self.tmp / "repo"
        (self.repo / "priv/llm_db/local/openai").mkdir(parents=True)
        (self.repo / "priv/llm_db/local/openai/provider.toml").write_text('id = "openai"\n')
        (self.repo / ".gitignore").write_text("/tmp/\n")
        self.calls = self.tmp / "calls"
        self.worker = self.tmp / "codex"
        # The stub worker records its arguments and writes nothing in the repository.
        self.worker.write_text(f'#!/bin/sh\nprintf "%s\\n" "$@" >> {self.calls}\n')
        self.worker.chmod(0o755)
        self.git("init", "-q", "-b", "main")
        self.git("add", ".")
        self.git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init")

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def git(self, *args):
        env = {**os.environ, "GIT_CONFIG_GLOBAL": "/dev/null"}
        return subprocess.run(["git", *args], cwd=self.repo, env=env, check=True,
                              capture_output=True, text=True).stdout

    def state(self):
        return (self.git("for-each-ref", "refs/heads"), self.git("worktree", "list", "--porcelain"),
                self.git("status", "--porcelain"))

    def loop(self, *args):
        return subprocess.run([sys.executable, str(LOOP), "--repo-root", str(self.repo),
                               "--codex-bin", str(self.worker), *args],
                              cwd=self.repo, capture_output=True, text=True)

    def test_previews_start_no_worker_and_change_nothing(self):
        before = self.state()
        for args in (["--providers", "openai"], ["--providers", "openai", "--mode", "audit-only"],
                     ["--provider-set", "popular_core"], ["--providers", "openai", "--mode", "pr"]):
            result = self.loop(*args)
            self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Mode: audit-only", self.loop("--providers", "openai").stdout)
        self.assertFalse(self.calls.exists())
        self.assertEqual(self.state(), before)

    def test_executed_audits_run_read_only_without_branches_or_worktrees(self):
        before = self.state()
        for args in ([], ["--mode", "audit-only"]):
            result = self.loop("--providers", "openai", "--execute", *args)
            self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.calls.read_text()
        self.assertEqual(calls.count("read-only"), 2)
        self.assertEqual(calls.count("Audit-only mode"), 2)
        self.assertIn(str(self.repo.resolve()), calls.splitlines())
        self.assertEqual(self.state(), before)


if __name__ == "__main__":
    unittest.main()
