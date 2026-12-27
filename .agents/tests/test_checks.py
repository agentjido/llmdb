"""Offline tests for the .agents commands. Run: python3 -m unittest discover -s .agents/tests

A fixture Git repository and a stub `mix` on PATH stand in for the real project, so
these tests need neither Elixir nor network access.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

AGENTS = Path(__file__).resolve().parents[1]
COMMANDS = ["setup", "resume", "preflight", "verify", "benchmark", "summarize"]
SNAPSHOT_ID = "a" * 64

# The stub records each call, then behaves as STUB_<TASK> says: an exit code, "empty"
# for a zero-test selection, or "touch" to rewrite the tracked snapshot. `mix test`
# prints STUB_OUT_<LAST ARGUMENT> verbatim when it is set.
STUB = textwrap.dedent(f"""\
    #!/bin/sh
    echo "$*" >> "$STUB_CALLS"
    task=$(echo "$1" | tr 'a-z.' 'A-Z_')
    eval mode=\\${{STUB_$task:-0}}
    case "$1" in
      catalog.verify) echo "Snapshot ID: {SNAPSHOT_ID}"; echo "✓ Catalog is strict and semantically reproducible." ;;
      plumbline) echo "Plumbline · llm_db"; echo "PASS · 2/2 checks" ;;
      run) echo "lookup: openai:gpt-6.2-sol revision={SNAPSHOT_ID}" ;;
      test) [ "$mode" = empty ] && {{ echo "0 tests, 0 failures"; exit 0; }}
            for last in "$@"; do :; done
            key=$(printf %s "$last" | tr 'a-z' 'A-Z' | tr -c 'A-Z0-9' '_')
            eval out=\\${{STUB_OUT_$key:-}}
            [ -n "$out" ] && {{ printf '%s\\n' "$out"; exit "$mode"; }}
            echo "3 tests, 0 failures, 1 excluded" ;;
    esac
    [ "$mode" = touch ] && {{ echo changed > priv/llm_db/snapshot.json; exit 0; }}
    [ "$mode" != 0 ] && echo "** (Mix) forced failure"
    exit "$mode"
""")


class AgentCommandsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.repo = self.tmp / "repo"
        for name, text in {"mix.lock": "%{}\n", "priv/llm_db/snapshot.json": "{}\n",
                           "priv/llm_db/local/openai/provider.toml": "id = \"openai\"\n",
                           "priv/llm_db/catalog.cdb": "", "deps/.keep": "",
                           ".gitignore": "/tmp/\n/deps/\n/priv/llm_db/catalog.cdb\n"}.items():
            (self.repo / name).parent.mkdir(parents=True, exist_ok=True)
            (self.repo / name).write_text(text)
        bin_dir = self.tmp / "bin"
        bin_dir.mkdir()
        (bin_dir / "mix").write_text(STUB)
        (bin_dir / "mix").chmod(0o755)
        for tool, out in (("elixir", "1.20.5"), ("erl", "29")):
            (bin_dir / tool).write_text(f"#!/bin/sh\necho {out}\n")
            (bin_dir / tool).chmod(0o755)
        (self.tmp / "mix_home/archives/hex-2.0").mkdir(parents=True)
        self.calls = self.tmp / "calls"
        self.calls.touch()
        self.env = {"PATH": f"{bin_dir}:{os.environ['PATH']}", "STUB_CALLS": str(self.calls),
                    "MIX_HOME": str(self.tmp / "mix_home"), "HOME": str(self.tmp),
                    "GIT_CONFIG_GLOBAL": "/dev/null"}
        self.git("init", "-q", "-b", "main")
        self.git("add", ".")
        self.git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init")

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.repo, env={**os.environ, **self.env},
                              check=True, capture_output=True, text=True).stdout

    def agent(self, command, *args, **stub):
        env = {**os.environ, **self.env, **{f"STUB_{k.upper()}": v for k, v in stub.items()}}
        return subprocess.run([str(AGENTS / command), *args], cwd=self.repo, env=env,
                              capture_output=True, text=True)

    def run_dir(self, result):
        line = next(l for l in result.stdout.splitlines() if l.startswith("Run directory: "))
        return self.repo / line.removeprefix("Run directory: ")

    def summary(self, result):
        return json.loads((self.run_dir(result) / "summary.json").read_text())

    def test_every_command_has_offline_help_and_rejects_bad_arguments(self):
        for command in COMMANDS:
            result = self.agent(command, "--help")
            self.assertEqual(result.returncode, 0, command)
            self.assertIn(f".agents/{command}", result.stdout)
            self.assertEqual(self.agent(command, "--bogus").returncode, 2, command)
        self.assertEqual(self.agent("summarize").returncode, 2)
        self.assertEqual(self.calls.read_text(), "")

    def test_quick_verify_passes_with_identity_and_lookup_revision(self):
        result = self.agent("verify", "--quick")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        data = self.summary(result)
        self.assertEqual((data["schema_version"], data["scope"], data["status"]), (1, "quick", "passed"))
        self.assertEqual(data["sha"], self.git("rev-parse", "HEAD").strip())
        self.assertFalse(data["dirty"])
        self.assertTrue(data["lock_digest"].startswith("sha256:"))
        self.assertEqual(data["tools"]["elixir"], "1.20.5")
        self.assertEqual(data["catalog"], {"snapshot_id": SNAPSHOT_ID, "reproducible": True,
                                           "lookup": "openai:gpt-6.2-sol",
                                           "lookup_revision": SNAPSHOT_ID,
                                           "revision_matches_snapshot_id": True})
        for step in data["steps"][:-1]:
            self.assertEqual(set(step) >= {"command", "status", "duration_ms", "log"}, True)
            self.assertFalse(Path(step["log"]).is_absolute())
            self.assertTrue((self.run_dir(result) / step["log"]).is_file())
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_failure_keeps_real_exit_code_and_json_report(self):
        result = self.agent("verify", "--quick", catalog_verify="7")
        self.assertEqual(result.returncode, 7)
        run_dir = self.run_dir(result)
        report = self.agent("summarize", str(run_dir), "--json")
        self.assertEqual(report.returncode, 7)
        data = json.loads(report.stdout)
        self.assertEqual(data["status"], "failed")
        self.assertEqual(data["steps"][0]["exit_code"], 7)
        text = self.agent("summarize", str(run_dir)).stdout
        self.assertIn("first problem: catalog.verify failed (exit 7)", text)
        self.assertNotIn("forced failure", text)  # raw errors stay in the log
        self.assertIn("    log: logs/catalog-verify.log", text)

    def test_full_verify_counts_tests_and_flags_empty_selection_incomplete(self):
        passed = self.agent("verify")
        self.assertEqual(passed.returncode, 0, passed.stdout)
        steps = {s["name"]: s for s in self.summary(passed)["steps"]}
        self.assertEqual(steps["test suite"]["counts"], {"tests": 3, "failures": 0, "excluded": 1})
        self.assertEqual(steps["plumbline"]["status"], "passed")
        self.assertEqual(self.calls.read_text().count("catalog.verify"), 1)
        empty = self.agent("verify", test="empty")
        self.assertEqual(empty.returncode, 3)
        self.assertEqual(self.summary(empty)["status"], "incomplete")

    def test_counts_read_both_exunit_summary_formats(self):
        sys.path.insert(0, str(AGENTS / "lib"))
        from checks import counts
        cases = {
            # Elixir 1.20, from real runs.
            "Result: 70 passed, 6437 excluded": {"tests": 70, "failures": 0, "excluded": 6437},
            "All tests have been excluded.\nResult: 0 tests, 6437 excluded":
                {"tests": 0, "failures": 0, "excluded": 6437},
            "\x1b[32mResult: 2 passed\x1b[0m": {"tests": 2, "failures": 0},
            "Result: 2/3 passed (1 doctest, 2/2 tests), 1 skipped, 4 excluded\nFailed: 1 doctest":
                {"tests": 3, "failures": 1, "skipped": 1, "excluded": 4},
            # Elixir 1.18 and 1.19.
            "1 doctest, 3 tests, 1 failure, 2 excluded": {"tests": 4, "failures": 1, "excluded": 2},
            "0 tests, 0 failures, 6437 excluded": {"tests": 0, "failures": 0, "excluded": 6437},
            # No summary at all.
            "Compiling 3 files (.ex)\nGenerated llm_db app": {},
        }
        for output, expected in cases.items():
            self.assertEqual(counts(output), expected, output)

    def test_exit_code_decides_failure_and_counts_only_downgrade_a_pass(self):
        cases = [  # (exit code, `mix test` output, run exit, step status, reason)
            ("0", "Result: 70 passed, 6437 excluded", 0, "passed", None),
            ("1", "All tests have been excluded.\nResult: 0 tests, 6437 excluded", 1, "failed",
             "no tests selected"),
            ("0", "0 tests, 0 failures, 6437 excluded", 3, "incomplete", "no tests selected"),
            ("0", "Generated llm_db app", 3, "incomplete", "no ExUnit summary found"),
            ("2", "Result: 70 passed", 2, "failed", None),
        ]
        for code, output, run_exit, status, reason in cases:
            result = self.agent("verify", test=code, out_test=output)
            self.assertEqual(result.returncode, run_exit, output)
            suite = next(s for s in self.summary(result)["steps"] if s["name"] == "test suite")
            self.assertEqual((suite["status"], suite.get("reason")), (status, reason), output)
            self.assertEqual(suite["exit_code"], int(code))

    def test_first_problem_reports_only_safe_known_diagnoses(self):
        secret = "sk-live-SENTINEL-0123456789"
        plumbline = "\n".join([
            "Plumbline · llm_db",
            "  ✓ mix compile",
            "  * test error handling returns a failure tuple (0.1ms) [L#12]",  # passing decoy
            f"  * test error with token {secret} passes (0.2ms) [L#20]",
            "|    100.00% | LLMDB.LoadError                         |",  # passing table row
            f"Authorization: Bearer {secret}",
            "  ✗ mix test --cover 88.22% (minimum 90%)",
            "  ✗ goal · mix test --cover 88.22% (minimum 95%)",  # goals never fail a run
            "  ✗ public_api.missing (50)",
            "LLMDB",
            f"  ✗ secret check with {secret}",  # unknown shapes stay in the log
            f"** (RuntimeError) raw error with {secret}",
            "FAIL · 30/34 checks",
        ])
        catalog = (
            "** (Mix) LLMDB catalog build failed:\n\n"
            "19:28:36.415 [warning] Dropped 1 invalid model(s) from LLMDB.Sources.Local: "
            '[%{error: "[%Zoi.Error{code: :invalid_type, issue: {\\"invalid type: expected '
            'boolean\\", [type: :boolean]}, message: \\"invalid type: expected boolean\\", '
            'path: [:catalog_only]}]", id: "gpt-6.2-sol-healthcare", provider: "openai"}]\n'
            f"** (MatchError) no match of right hand side value: {secret}\n")
        expected = {
            "plumbline": ["plumbline check mix test --cover failed: 88.22% is below the 90% minimum",
                          "plumbline check public_api.missing failed with 50 findings"],
            "catalog.verify": ["invalid openai:gpt-6.2-sol-healthcare field catalog_only "
                               "(invalid_type) dropped by LLMDB.Sources.Local"],
            "test suite": ["2 of 1300 tests failed"],
            "quality": [],
        }
        logs = {"plumbline": plumbline, "catalog.verify": catalog, "quality": plumbline[:120],
                "test suite": f"  1) test error path leaks {secret}\nResult: 1298/1300 passed"}
        for name, lines in expected.items():
            run_dir = self.repo / "tmp/agents/runs" / name.replace(" ", "-")
            (run_dir / "logs").mkdir(parents=True)
            (run_dir / "logs/step.log").write_text(logs[name])
            step = {"name": name, "status": "failed", "exit_code": 1, "log": "logs/step.log",
                    "counts": {"tests": 1300, "failures": 2} if name == "test suite" else {}}
            (run_dir / "summary.json").write_text(json.dumps(
                {"schema_version": 1, "command": "verify", "scope": "full", "status": "failed",
                 "steps": [step]}))
            for args in ([], ["--json"]):
                result = self.agent("summarize", str(run_dir), *args)
                self.assertEqual(result.returncode, 1)
                self.assertNotIn("SENTINEL", result.stdout + result.stderr)
                self.assertNotIn("LoadError", result.stdout)
            text = self.agent("summarize", str(run_dir)).stdout
            problem = text[text.index("first problem:"):].splitlines()
            self.assertEqual(problem, [f"first problem: {name} failed (exit 1)",
                                       *[f"    {line}" for line in lines], "    log: logs/step.log"])

    def test_snapshot_rewrite_fails_the_guard(self):
        result = self.agent("verify", "--quick", catalog_verify="touch")
        self.assertNotEqual(result.returncode, 0)
        guard = self.summary(result)["steps"][-1]
        self.assertEqual((guard["status"], guard["changed"]), ("failed", ["files"]))

    def test_summarize_never_runs_mix_and_marks_old_pass_stale(self):
        run_dir = self.run_dir(self.agent("verify", "--quick"))
        self.calls.write_text("")
        self.assertEqual(self.agent("summarize", str(run_dir)).returncode, 0)
        (self.repo / "priv/llm_db/local/openai/provider.toml").write_text("id = \"other\"\n")
        stale = self.agent("summarize", str(run_dir))
        self.assertEqual(stale.returncode, 3)
        self.assertIn("STALE", stale.stdout)
        self.assertEqual(self.calls.read_text(), "")

    def test_setup_then_resume_detects_changed_lockfile(self):
        self.assertEqual(self.agent("setup", "--no-plt").returncode, 0)
        self.assertIn("deps.get --check-locked", self.calls.read_text())
        self.calls.write_text("")
        self.assertEqual(self.agent("resume").returncode, 0)
        (self.repo / "mix.lock").write_text("%{changed: true}\n")
        result = self.agent("resume")
        self.assertEqual(result.returncode, 3)
        self.assertIn("lock_digest changed", result.stdout)
        self.assertIn("recover with `.agents/setup`", result.stdout)
        self.assertEqual(self.calls.read_text(), "")

    def test_preflight_reports_missing_mix_with_recovery(self):
        bin_dir = self.tmp / "bin"
        (bin_dir / "mix").unlink()
        (bin_dir / "python3").symlink_to(sys.executable)
        (bin_dir / "git").symlink_to(shutil.which("git"))
        self.env["PATH"] = str(bin_dir)
        shutil.rmtree(self.repo / "deps")
        result = self.agent("preflight")
        self.assertEqual(result.returncode, 1)
        self.assertIn("mix on PATH failed", result.stdout)
        self.assertIn("install Elixir", result.stdout)

    # Real output of test/perf/catalog_test.exs on Elixir 1.20.
    BENCH = "8 exact reads used 780 reductions, one scan used 553998\nResult: 1 passed, 1 excluded"
    ONE = "Result: 1 passed, 1 excluded"
    NONE = "All tests have been excluded.\nResult: 0 tests, 2 excluded"

    def test_benchmark_reports_reductions_and_load_separately(self):
        result = self.agent("benchmark", out_bench=self.BENCH, out_load=self.ONE)
        self.assertEqual(result.returncode, 0, result.stdout)
        bench, load = self.summary(result)["steps"][:2]
        self.assertEqual(bench["reductions"], {"lookups": 8, "indexed": 780, "scan": 553998})
        self.assertEqual(load["counts"], {"tests": 1, "failures": 0, "excluded": 1})
        self.assertIn("--only load", load["command"])

    def test_benchmark_rejects_a_lost_or_doubled_tag(self):
        # Combined, `--only bench --only load` prints "Result: 1 passed, 1 excluded" and
        # exits 0 when the load test loses its tag. Run per tag, the gap is visible.
        lost = self.agent("benchmark", test="1", out_bench=self.BENCH, out_load=self.NONE)
        self.assertEqual(lost.returncode, 1)
        load = self.summary(lost)["steps"][1]
        self.assertEqual((load["status"], load["reason"]), ("failed", "no tests selected"))
        doubled = self.agent("benchmark", out_bench=self.BENCH.replace(self.ONE, "Result: 2 passed"),
                             out_load=self.ONE)
        self.assertEqual(doubled.returncode, 3)
        bench = self.summary(doubled)["steps"][0]
        self.assertEqual((bench["status"], bench["reason"]),
                         ("incomplete", "selected 2 tests, expected 1"))
        silent = self.agent("benchmark", out_bench=self.ONE, out_load=self.ONE)
        self.assertEqual(silent.returncode, 3)
        self.assertEqual(self.summary(silent)["steps"][0]["reason"], "no reduction counts in output")

if __name__ == "__main__":
    unittest.main()
