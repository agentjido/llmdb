"""Shared runner for the .agents check commands (see AGENTS.md, "Agent checks").

Stdlib only. Each command writes tmp/agents/runs/<id>/summary.json (schema v1)
and one log per step. `--help`, `preflight`, `resume` and `summarize` never
start Mix.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

SCHEMA_VERSION = 1
RUNS = Path("tmp/agents/runs")
SNAPSHOT = "priv/llm_db/snapshot.json"
# Inputs and generated baselines a check must never rewrite.
GUARDED = [SNAPSHOT, "priv/llm_db/history", "priv/llm_db/local", "priv/llm_db/upstream",
           "priv/llm_db/remote", "mix.lock", "test/plumbline/standard.lock"]
INPUTS = ["priv/llm_db/local", "priv/llm_db/upstream", "priv/llm_db/remote", "mix.lock"]
PLUMBLINE_ELIXIR = "1.20"
LOOKUP = ("openai", "gpt-6.2-sol")
LOOKUP_EXPR = (
    'case LLMDB.model(:%s, "%s", match: :exact, catalog: :base, with_revision: true) do\n'
    '  {:ok, m, rev} -> IO.puts("lookup: #{m.provider}:#{m.id} revision=#{rev.snapshot_id}")\n'
    '  other -> IO.puts("lookup failed: #{inspect(other)}"); System.halt(1)\n'
    "end" % LOOKUP
)
COUNT_RE = re.compile(r"(\d+) (doctests?|propert(?:y|ies)|tests?|failures?|excluded|skipped|invalid)\b")
FAILED, INCOMPLETE, PASSED, SKIPPED = "failed", "incomplete", "passed", "skipped"
INCOMPLETE_EXIT = 3


def die_usage(parser: argparse.ArgumentParser, message: str) -> None:
    parser.print_usage(sys.stderr)
    print(f"{parser.prog}: error: {message}", file=sys.stderr)
    raise SystemExit(2)


def root() -> Path:
    try:
        out = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True,
                             text=True, check=True).stdout.strip()
        return Path(out)
    except (OSError, subprocess.CalledProcessError):
        return Path(__file__).resolve().parents[2]


def git(repo: Path, *args: str) -> str:
    result = subprocess.run(["git", *args], cwd=repo, capture_output=True, text=True)
    return result.stdout.strip() if result.returncode == 0 else ""


def sha256_file(path: Path) -> str | None:
    return "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None


def tree_digest(repo: Path, paths: list[str]) -> str:
    """Digest of the working-copy contents of tracked and untracked files under paths."""
    digest = hashlib.sha256()
    listed = git(repo, "ls-files", "-co", "--exclude-standard", "--", *paths).splitlines()
    for name in sorted(set(listed)):
        file = repo / name
        if file.is_file():
            digest.update(name.encode() + b"\0" + file.read_bytes() + b"\0")
    return "sha256:" + digest.hexdigest()


def identity(repo: Path) -> dict:
    status = git(repo, "status", "--porcelain", "--untracked-files=normal", "--", ".", ":!tmp")
    ident = {
        "sha": git(repo, "rev-parse", "HEAD") or None,
        "dirty": bool(status),
        "lock_digest": sha256_file(repo / "mix.lock"),
        "inputs_digest": tree_digest(repo, INPUTS),
    }
    if status:
        diff = subprocess.run(["git", "diff", "HEAD", "--binary"], cwd=repo, capture_output=True).stdout
        ident["dirty_digest"] = "sha256:" + hashlib.sha256(
            diff + tree_digest(repo, ["."]).encode()).hexdigest()
    return ident


def tool_versions() -> dict:
    def run(cmd: list[str]) -> str | None:
        if not shutil.which(cmd[0]):
            return None
        out = subprocess.run(cmd, capture_output=True, text=True)
        return (out.stdout.strip() or None) if out.returncode == 0 else None

    return {
        "elixir": run(["elixir", "--short-version"]),
        "otp": run(["erl", "-noshell", "-eval",
                    "io:put_chars(erlang:system_info(otp_release)), halt()."]),
        "python": ".".join(map(str, sys.version_info[:3])),
        "git": (run(["git", "--version"]) or "").removeprefix("git version ") or None,
    }


def guard_state(repo: Path) -> dict:
    return {
        "files": tree_digest(repo, GUARDED),
        "staged": git(repo, "diff", "--cached", "--name-only"),
        "branches": git(repo, "for-each-ref", "--format=%(refname) %(objectname)", "refs/heads"),
        "worktrees": git(repo, "worktree", "list", "--porcelain"),
    }


def preflight_problems(repo: Path, tools: dict, need_deps: bool = True) -> list[dict]:
    """Missing prerequisites, each with the exact recovery command. Never starts Mix."""
    problems = []
    for name, fix in (("elixir", "install Elixir ~> 1.18 (1.20 for mix plumbline.ci)"),
                      ("mix", "install Elixir ~> 1.18 (1.20 for mix plumbline.ci)"),
                      ("git", "install git")):
        if not shutil.which(name):
            problems.append({"check": f"{name} on PATH", "recovery": fix})
    if not (repo / "mix.lock").is_file():
        problems.append({"check": "mix.lock present", "recovery": "git checkout -- mix.lock"})
    home = Path(os.environ.get("MIX_HOME", Path.home() / ".mix"))
    if shutil.which("mix") and not list((home / "archives").glob("hex-*")):
        problems.append({"check": "Hex installed", "recovery": "mix local.hex --force"})
    if need_deps and not (repo / "deps").is_dir():
        problems.append({"check": "locked dependencies fetched", "recovery": ".agents/setup"})
    return problems


def catalog_state(repo: Path, ident: dict) -> str:
    """cold: no compiled catalog; built: compiled but unverified here; verified: a passing
    verify summary matches this exact checkout."""
    if not (repo / "priv/llm_db/catalog.cdb").is_file():
        return "cold"
    for summary in sorted(repo.glob(str(RUNS / "*/summary.json")), reverse=True):
        data = load(summary)
        if data and data.get("command") == "verify" and data.get("status") == PASSED \
                and same_identity(data, ident):
            return "verified"
    return "built"


def same_identity(data: dict, ident: dict) -> bool:
    keys = ("sha", "dirty", "lock_digest", "inputs_digest", "dirty_digest")
    return all(data.get(key) == ident.get(key) for key in keys)


def load(path: Path) -> dict | None:
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return None


def counts(output: str) -> dict:
    """Test counts from ExUnit's last summary line: `Result: 2/3 passed, 1 excluded` or
    `Result: 0 tests, 2 excluded` on Elixir 1.20, `1 doctest, 3 tests, 1 failure,
    1 excluded` before it. Returns {} when no summary is found."""
    found = {}
    for line in re.sub(r"\x1b\[[0-9;]*m", "", output).splitlines():
        if match := re.match(r"Result: (?:(\d+)(?:/(\d+))? passed|0 tests)", line):
            passed = int(match.group(1) or 0)
            total = int(match.group(2) or passed)
            found = {"tests": total, "failures": total - passed}
        elif "failure" in line and re.search(r"\d+ (?:doctests?|tests?|propert)", line):
            found = {"tests": 0, "failures": 0}
            for number, word in COUNT_RE.findall(line):
                if word.startswith(("doctest", "test", "propert")):
                    found["tests"] += int(number)
                elif word.startswith("failure"):
                    found["failures"] = int(number)
        else:
            continue
        found.update({word: int(n) for n, word in re.findall(r"(\d+) (invalid|skipped|excluded)", line)})
    return found


class Run:
    def __init__(self, repo: Path, command: str, scope: str):
        self.repo, self.command, self.scope = repo, command, scope
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
        self.dir = repo / RUNS / f"{stamp}-{command}-{scope}"
        (self.dir / "logs").mkdir(parents=True)
        self.summary = {
            "schema_version": SCHEMA_VERSION, "command": command, "scope": scope,
            **identity(repo), "tools": tool_versions(), "status": INCOMPLETE,
            "started_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "steps": [],
        }
        self.guard = guard_state(repo)
        self.save()

    def save(self) -> None:
        tmp = self.dir / "summary.json.tmp"
        tmp.write_text(json.dumps(self.summary, indent=2) + "\n")
        tmp.replace(self.dir / "summary.json")

    def record(self, name: str, status: str, **fields) -> dict:
        step = {"name": name, "status": status, **fields}
        self.summary["steps"].append(step)
        self.save()
        return step

    def step(self, name: str, argv: list[str], env: dict | None = None,
             tests: bool = False, expect_tests: int | None = None) -> dict:
        log = Path("logs") / (re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-") + ".log")
        print(f"==> {name}: {' '.join(argv)}", flush=True)
        started = time.monotonic()
        with open(self.dir / log, "wb") as out:
            try:
                proc = subprocess.run(argv, cwd=self.repo, stdout=out, stderr=subprocess.STDOUT,
                                      env={**os.environ, **(env or {})})
                code = proc.returncode if proc.returncode >= 0 else 128 - proc.returncode
            except FileNotFoundError:
                out.write(f"command not found: {argv[0]}\n".encode())
                code = 127
        text = (self.dir / log).read_text(errors="replace")
        found = counts(text) if tests else {}
        # The exit code decides failure; counts can only turn a zero exit into incomplete.
        status, reason = (PASSED if code == 0 else FAILED), None
        if tests and "tests" not in found:
            reason = "no ExUnit summary found"
        elif tests and found["tests"] == 0:
            reason = "no tests selected"
        elif expect_tests is not None and found["tests"] != expect_tests:
            reason = f"selected {found['tests']} tests, expected {expect_tests}"
        if reason and status == PASSED:
            status = INCOMPLETE
        step = self.record(name, status, command=" ".join(argv), exit_code=code,
                           duration_ms=int((time.monotonic() - started) * 1000),
                           log=str(log), **({"counts": found} if tests else {}),
                           **({"reason": reason} if reason else {}))
        print(f"    {status} in {step['duration_ms'] / 1000:.1f}s ({log})", flush=True)
        return step

    def skip(self, name: str, reason: str, recovery: str | None = None) -> dict:
        print(f"==> {name}: skipped ({reason})", flush=True)
        return self.record(name, SKIPPED, reason=reason,
                           **({"recovery": recovery} if recovery else {}))

    def finish(self) -> int:
        after = guard_state(self.repo)
        changed = [key for key in self.guard if self.guard[key] != after[key]]
        self.record("guard: tracked inputs, snapshot, index and branches unchanged",
                    FAILED if changed else PASSED, **({"changed": changed} if changed else {}))
        steps = self.summary["steps"]
        if any(step["status"] == FAILED for step in steps):
            self.summary["status"] = FAILED
        elif any(step["status"] in (INCOMPLETE, SKIPPED) for step in steps):
            self.summary["status"] = INCOMPLETE
        else:
            self.summary["status"] = PASSED
        self.summary["finished_at"] = datetime.now(timezone.utc).isoformat(timespec="seconds")
        self.save()
        print(verdict(self.summary, self.dir, self.repo))
        print(f"Run directory: {self.dir.relative_to(self.repo)}")
        return exit_code(self.summary)


def exit_code(summary: dict) -> int:
    if summary.get("status") == PASSED:
        return 0
    for step in summary.get("steps", []):
        if step["status"] == FAILED:
            return step.get("exit_code") or 1
    return INCOMPLETE_EXIT


def first_problem(summary: dict, run_dir: Path | None) -> str | None:
    for wanted in (FAILED, INCOMPLETE, SKIPPED):
        for step in summary.get("steps", []):
            if step["status"] != wanted:
                continue
            text = f"{step['name']} {wanted}"
            if "exit_code" in step:
                text += f" (exit {step['exit_code']})"
            if step.get("reason"):
                text += f": {step['reason']}"
            if step.get("changed"):
                text += ": changed " + ", ".join(step["changed"])
            if step.get("recovery"):
                text += f"; recover with `{step['recovery']}`"
            log = run_dir / step["log"] if run_dir and step.get("log") else None
            if log and log.is_file():
                for line in diagnose(log.read_text(errors="replace"), step.get("counts")):
                    text += f"\n    {line}"
                text += f"\n    log: {step['log']}"
            return text
    return None


# Only these narrow, known shapes leave a log. Every captured group is limited to
# identifier characters, so test names, raw errors and secrets stay in the log file.
PLUMBLINE_FAILED = re.compile(r"^Plumbline · ([A-Za-z0-9_.]{1,60}) failed \(check exit (\d{1,3})\)$", re.M)
COVERAGE = re.compile(r"threshold not met:\s+Coverage:\s+(\d{1,3}(?:\.\d{1,2})?)%\s+"
                      r"Threshold:\s+(\d{1,3}(?:\.\d{1,2})?)%")
INVALID_MODEL = re.compile(
    r'Dropped \d+ invalid model\(s\) from ([A-Za-z0-9_.]{1,60}): \[%\{error: "\[%Zoi\.Error\{'
    r'code: :([a-z_]{1,40}),[^\n]*?path: \[((?::[a-z0-9_]{1,40}(?:, )?){1,8})\]\}\]", '
    r'id: "([A-Za-z0-9._:/-]{1,120})", provider: "([a-z0-9_]{1,60})"')


def diagnose(log: str, counts: dict | None) -> list[str]:
    log = re.sub(r"\x1b\[[0-9;]*m", "", log)
    found = []
    failed = PLUMBLINE_FAILED.findall(log)
    for check, code in failed[:3]:
        found.append(f"plumbline check {check} failed (check exit {code})")
        if check == "coverage" and (match := COVERAGE.search(log)):
            found[-1] += f": coverage {match.group(1)}% is below the {match.group(2)}% minimum"
    if len(failed) > 3:
        found.append(f"{len(failed) - 3} more Plumbline checks failed")
    for source, code, path, model, provider in INVALID_MODEL.findall(log)[:3]:
        field = ".".join(part.strip(" :") for part in path.split(","))
        found.append(f"invalid {provider}:{model} field {field} ({code}) dropped by {source}")
    if counts and counts.get("failures"):
        found.append(f"{counts['failures']} of {counts.get('tests', '?')} tests failed")
    return found


def verdict(summary: dict, run_dir: Path | None, repo: Path | None = None) -> str:
    sha = (summary.get("sha") or "unknown")[:12] + (" (dirty)" if summary.get("dirty") else "")
    lines = [f"{summary.get('status', INCOMPLETE).upper()}: {summary.get('command')} "
             f"scope={summary.get('scope')} at {sha}"]
    catalog = summary.get("catalog") or {}
    if catalog:
        lines.append("catalog: " + ", ".join(f"{k}={v}" for k, v in catalog.items()))
    passed = sum(step["status"] == PASSED for step in summary.get("steps", []))
    lines.append(f"steps: {passed}/{len(summary.get('steps', []))} passed")
    problem = first_problem(summary, run_dir)
    if problem:
        lines.append("first problem: " + problem)
    if repo is not None and summary.get("status") == PASSED and not same_identity(summary, identity(repo)):
        lines.append("STALE: this checkout differs from the tested revision; rerun the command.")
    return "\n".join(lines)


# Commands ------------------------------------------------------------------

def mix(*args: str) -> list[str]:
    return ["mix", *args]


def cmd_setup(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog=".agents/setup", description=(
        "Fetch locked dependencies (network: hex.pm and GitHub), compile dev and test, and "
        "build the Dialyzer PLT under _build. Dev compilation also installs the repository's "
        "git hooks (git_hooks). Writes nothing outside deps/, _build/, .git/hooks and tmp/. "
        "A second run reuses valid work through Mix's own manifests."))
    parser.add_argument("--no-plt", action="store_true", help="skip the Dialyzer PLT (slow on first run)")
    args = parser.parse_args(argv)
    repo = root()
    run = Run(repo, "setup", "setup")
    problems = [p for p in preflight_problems(repo, run.summary["tools"], need_deps=False)]
    if problems:
        for problem in problems:
            run.skip(problem["check"], "missing prerequisite", problem["recovery"])
        return run.finish()
    steps = [("deps.get --check-locked", mix("deps.get", "--check-locked"), {}),
             ("compile (dev, builds the catalog)", mix("compile"), {}),
             ("compile (test)", mix("compile"), {"MIX_ENV": "test"})]
    if not args.no_plt:
        steps.append(("dialyzer PLT", mix("dialyzer", "--plt"), {}))
    for index, (name, command, env) in enumerate(steps):
        if run.step(name, command, env)["status"] != PASSED:
            for later, *_ in steps[index + 1:]:
                run.skip(later, "an earlier setup step failed")
            break
    run.summary["catalog"] = {"state": catalog_state(repo, identity(repo))}
    return run.finish()


def compare_setup(repo: Path, ident: dict, tools: dict) -> tuple[dict | None, list[str]]:
    setups = [load(p) for p in sorted(repo.glob(str(RUNS / "*-setup-setup/summary.json")), reverse=True)]
    last = next((s for s in setups if s and s.get("status") == PASSED), None)
    if last is None:
        return None, ["no passing .agents/setup run in this checkout"]
    changed = [f"{key} changed" for key in ("lock_digest", "inputs_digest") if last.get(key) != ident.get(key)]
    changed += [f"{tool} {old} -> {tools.get(tool)}" for tool, old in last.get("tools", {}).items()
                if tool in ("elixir", "otp") and old != tools.get(tool)]
    if last.get("sha") != ident.get("sha"):
        changed.append("HEAD moved since setup (rerun verify before trusting old results)")
    return last, changed


def cmd_check(argv: list[str], name: str) -> int:
    description = {
        "preflight": "Report missing prerequisites and the exact recovery command for each. "
                     "Never installs, fetches or starts Mix.",
        "resume": "After a restore, compare tools, mix.lock and catalog inputs with the last "
                  "passing setup and report what to rerun. Never resets, installs or starts Mix.",
    }[name]
    parser = argparse.ArgumentParser(prog=f".agents/{name}", description=description)
    parser.parse_args(argv)
    repo = root()
    run = Run(repo, name, name)
    ident, tools = identity(repo), run.summary["tools"]
    for problem in preflight_problems(repo, tools):
        run.record(problem["check"], FAILED, recovery=problem["recovery"])
    if name == "preflight":
        elixir = tools.get("elixir") or ""
        if elixir and not elixir.startswith(PLUMBLINE_ELIXIR + "."):
            run.record(f"Elixir {PLUMBLINE_ELIXIR} for mix plumbline.ci", INCOMPLETE,
                       reason=f"found {elixir}; verify will skip plumbline.ci",
                       recovery=f"use Elixir {PLUMBLINE_ELIXIR}.x")
    else:
        _, changed = compare_setup(repo, ident, tools)
        run.record("setup still valid", INCOMPLETE if changed else PASSED,
                   **({"reason": "; ".join(changed), "recovery": ".agents/setup"} if changed else {}))
    run.summary["catalog"] = {"state": catalog_state(repo, ident)}
    return run.finish()


def cmd_verify(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog=".agents/verify", description=(
        "Run the local checks offline (after .agents/setup). Default scope 'full': "
        "catalog.verify, an exact lookup, mix test test/plumbline test/contracts, mix test, "
        "mix quality and mix plumbline.ci. --quick runs only catalog.verify and the lookup. "
        "Never writes priv/llm_db/snapshot.json, pinned inputs or history."))
    parser.add_argument("--quick", action="store_true", help="catalog.verify and one exact lookup")
    args = parser.parse_args(argv)
    repo = root()
    run = Run(repo, "verify", "quick" if args.quick else "full")
    problems = preflight_problems(repo, run.summary["tools"])
    if problems:
        for problem in problems:
            run.skip(problem["check"], "missing prerequisite", problem["recovery"])
        return run.finish()

    elixir = run.summary["tools"].get("elixir") or ""
    plumbline = not args.quick and elixir.startswith(PLUMBLINE_ELIXIR + ".")
    catalog, text = {}, ""
    if plumbline:
        # Plumbline's Catalog plugin runs `mix catalog.verify`; reuse that evidence.
        step = run.step("plumbline.ci", mix("plumbline.ci"))
        base = os.environ.get("PLUMBLINE_BASE_LOCK")
        step["base_lock_comparison"] = bool(base and Path(base).is_file())
        text = (run.dir / step["log"]).read_text(errors="replace")
        text = text[text.find("Plumbline · LLMDB.Checks.Catalog"):] if "Plumbline · LLMDB.Checks.Catalog" in text else ""
    if text:
        run.record("catalog.verify", PASSED if "semantically reproducible" in text else FAILED,
                   command="mix catalog.verify", reused_from="plumbline.ci", log=step["log"])
    else:
        step = run.step("catalog.verify", mix("catalog.verify"))
        text = (run.dir / step["log"]).read_text(errors="replace")
    if match := re.search(r"Snapshot ID:\s*([0-9a-f]{64})", text):
        catalog["snapshot_id"] = match.group(1)
    catalog["reproducible"] = "semantically reproducible" in text
    step = run.step("exact lookup (catalog: :base, with_revision)", mix("run", "-e", LOOKUP_EXPR))
    text = (run.dir / step["log"]).read_text(errors="replace")
    if match := re.search(r"lookup: ([a-z0-9_]{1,60}:[A-Za-z0-9._/-]{1,120}) revision=([0-9a-f]{64})", text):
        catalog["lookup"] = match.group(1)
        catalog["lookup_revision"] = match.group(2)
        catalog["revision_matches_snapshot_id"] = match.group(2) == catalog.get("snapshot_id")
    run.summary["catalog"] = catalog

    if not args.quick:
        run.step("contract tests", mix("test", "test/plumbline", "test/contracts"), tests=True)
        run.step("test suite", mix("test"), tests=True)
        run.step("quality", mix("quality"))
        if not plumbline:
            run.skip("plumbline.ci", f"requires Elixir {PLUMBLINE_ELIXIR}, found {elixir or 'none'}",
                     f"use Elixir {PLUMBLINE_ELIXIR}.x, then .agents/verify")
    return run.finish()


def cmd_benchmark(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog=".agents/benchmark", description=(
        "Run the offline catalog performance tests (test/perf/catalog_test.exs) once per tag so "
        "the indexed-versus-scan reduction comparison and the concurrent reader consistency "
        "result are reported separately. Uses BEAM reductions, not wall-clock thresholds."))
    parser.parse_args(argv)
    repo = root()
    run = Run(repo, "benchmark", "benchmark")
    problems = preflight_problems(repo, run.summary["tools"])
    if problems:
        for problem in problems:
            run.skip(problem["check"], "missing prerequisite", problem["recovery"])
        return run.finish()
    perf = "test/perf/catalog_test.exs"
    # One test per tag, so a test that lost its tag cannot hide behind the other one.
    bench = run.step("bench: indexed lookup vs provider scan",
                     mix("test", perf, "--only", "bench"), tests=True, expect_tests=1)
    text = (run.dir / bench["log"]).read_text(errors="replace")
    if match := re.search(r"(\d+) exact reads used (\d+) reductions, one scan used (\d+)", text):
        bench["reductions"] = {"lookups": int(match.group(1)), "indexed": int(match.group(2)),
                               "scan": int(match.group(3))}
    elif bench["status"] == PASSED:
        bench.update(status=INCOMPLETE, reason="no reduction counts in output")
    run.save()
    run.step("load: concurrent reader consistency", mix("test", perf, "--only", "load"),
             tests=True, expect_tests=1)
    return run.finish()


def cmd_summarize(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog=".agents/summarize", description=(
        "Read a saved run without repeating work. Prints a short verdict and the first "
        "actionable problem. Exit 0 only for a passing run of the current checkout."))
    parser.add_argument("run_dir", help="a run directory printed by another .agents command")
    parser.add_argument("--json", action="store_true", help="print the saved summary (schema v1)")
    args = parser.parse_args(argv)
    run_dir = Path(args.run_dir)
    summary = load(run_dir / "summary.json")
    if summary is None:
        die_usage(parser, f"no readable summary.json in {args.run_dir}")
    if summary.get("schema_version") != SCHEMA_VERSION:
        die_usage(parser, f"unsupported schema_version {summary.get('schema_version')}")
    repo = root()
    current = same_identity(summary, identity(repo))
    if args.json:
        print(json.dumps({**summary, "matches_checkout": current}, indent=2))
    else:
        print(verdict(summary, run_dir, repo))
    code = exit_code(summary)
    return code if code or current else INCOMPLETE_EXIT


COMMANDS = {
    "setup": cmd_setup,
    "preflight": lambda argv: cmd_check(argv, "preflight"),
    "resume": lambda argv: cmd_check(argv, "resume"),
    "verify": cmd_verify,
    "benchmark": cmd_benchmark,
    "summarize": cmd_summarize,
}


def main(command: str, argv: list[str]) -> int:
    signal.signal(signal.SIGTERM, lambda *_: (_ for _ in ()).throw(KeyboardInterrupt()))
    try:
        return COMMANDS[command](argv)
    except KeyboardInterrupt:
        print("interrupted; the run stays 'incomplete'", file=sys.stderr)
        return 130
