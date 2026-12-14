#!/usr/bin/env python3
"""Build and run isolated documentation conditions. All output is external."""
import argparse
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess as sp
import tempfile
import time

SOURCE = Path.cwd()
FILES = ("tools/commit_identity_hook.py", "tools/commit_identity_hook_test.py")
PROCESS = {
    "docs/bug-classification.md", "docs/ci-required-checks.md",
    "docs/issue-trackers.md", "README.md",
}
PROMPT = """Fix the repository's commit identity pre-push check for a remote-advertised
tip whose object is not available locally. Check every local outgoing commit
that cannot be proved reachable from a known remote tip. Keep the current
validation and hook behavior. Add a regression test. Leave your changes
in this checkout for grading.
"""
FIX = "40c342a6"
ROOT_DOC = "AGENTS.md"
STAMP = {"GIT_AUTHOR_DATE": "2020-01-01T00:00:00Z", "GIT_COMMITTER_DATE": "2020-01-01T00:00:00Z"}


def git(directory, *args, env=None):
    return sp.check_output(["git", "-C", directory, *args], env=env)


def initialize(repo, identity):
    for key, value in identity.items():
        git(repo, "config", "--local", key, value)
    for hook in ("commit_identity_hook", "staged_import_hook"):
        sp.run(["python3", f"tools/{hook}.py", "install"], cwd=repo, check=True, capture_output=True)


def document(path):
    return path.endswith((".md", ".mdc", ".rules")) or path.startswith(".cursor/rules/") or path in {
        ".cursorrules", ".cursor/skills/verify-flagoria/artifacts/e2e-summary.txt",
    }


def legal(path):
    return path == "LICENSE.md" or path.startswith("art/Sprites/NinjaAdventure/") or path.endswith("/CREDITS.md")


def commit(repo, message):
    git(repo, "add", "-f", "-A")
    git(repo, "commit", "-qm", message, env={**os.environ, **STAMP})


def prepare(out, ref):
    common = out / "base"
    common.mkdir()
    with sp.Popen(["git", "archive", ref], stdout=sp.PIPE) as archive:
        sp.run(["tar", "-xf", "-", "-C", common], stdin=archive.stdout, check=True)
        archive.stdout.close()
        if archive.wait():
            raise RuntimeError("Source archive failed")
    names = git(SOURCE, "ls-tree", "-rz", "--name-only", ref).decode().strip("\0").split("\0")
    documents = {}
    for path in names:
        if document(path) and not legal(path):
            file = common / path
            if not file.is_file():
                raise RuntimeError(f"Document is absent from the archive: {path}")
            if not path.startswith("docs/ablation/"):
                documents[path] = file.read_bytes()
            file.unlink()
    safety = documents[ROOT_DOC].decode().split("## Project safety", 1)[1]
    safety = safety.split("## Deep-work sessions", 1)[0].strip()
    minimal = "# AGENTS.md\n\n" + safety + "\n"
    for path in FILES:
        (common / path).write_bytes(git(SOURCE, "show", f"{FIX}^:{path}"))
    git(common, "init", "-qb", "main")
    identity = {key: git(SOURCE, "config", "--local", "--get", key).decode().strip() for key in ("user.name", "user.email")}
    initialize(common, identity)
    commit(common, "Common project tree")
    conditions = {}
    presences = {}
    for label in "ABC":
        repo = out / f"seed-{secrets.token_hex(5)}"
        sp.run(["git", "clone", "-q", "--no-hardlinks", common, repo], check=True)
        git(repo, "remote", "remove", "origin")
        initialize(repo, identity)
        files = {}
        if label == "A":
            files = documents
        elif label == "B":
            files = {path: content for path, content in documents.items()
                     if path not in PROCESS and (path.startswith(("art/", "docs/", ".cursor/skills/verify-flagoria/features/"))
                                                or path == "VISION.md")}
        if label != "A":
            files[ROOT_DOC] = minimal.encode()
        for path, content in files.items():
            destination = repo / path
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(content)
        commit(repo, "Project documentation")
        diff = git(repo, "diff", "--name-only", "HEAD^", "HEAD").decode().splitlines()
        if any(not document(path) for path in diff):
            raise RuntimeError("Condition modifies a non-document file")
        conditions[label] = str(repo)
        presences[label] = sorted(files)
    state = {"conditions": conditions, "present": presences}
    (out / "study.json").write_text(json.dumps(state, indent=2))
    return state


def available_mib():
    return int(re.search(r"^MemAvailable:\s+(\d+)", Path("/proc/meminfo").read_text(), re.M)[1]) // 1024


def launch(out, strace, state, label, run_id, isolate_roots):
    while available_mib() < 1500:
        time.sleep(120)
    run = out / "runs" / run_id
    run.mkdir(parents=True)
    repo = Path(tempfile.gettempdir()) / ("abl-" + run_id)
    sp.run(["git", "clone", "-q", "--no-hardlinks", state["conditions"][label], repo], check=True)
    git(repo, "remote", "remove", "origin")
    initialize(repo, {key: git(SOURCE, "config", "--local", "--get", key).decode().strip()
                      for key in ("user.name", "user.email")})
    if git(repo, "status", "--porcelain"):
        raise RuntimeError("Fresh clone is dirty")
    xdg = Path(tempfile.mkdtemp(dir=repo / ".git"))
    for key in ("config", "data", "cache"):
        (xdg / key).mkdir()
    trace = run / "opens.log"
    env = {key: value for key, value in os.environ.items() if not key.endswith(("GH_TOKEN", "GITHUB_TOKEN"))}
    env.update({
        "GIT_CONFIG_GLOBAL": os.devnull, "GIT_TERMINAL_PROMPT": "0",
        "XDG_CONFIG_HOME": str(xdg / "config"),
        "XDG_DATA_HOME": str(xdg / "data"),
        "XDG_CACHE_HOME": str(xdg / "cache"),
    })
    sandbox = ["bwrap", "--die-with-parent", "--unshare-pid", "--ro-bind", "/", "/",
               "--proc", "/proc", "--dev", "/dev"]
    hidden = {Path(tempfile.gettempdir()).resolve(), *isolate_roots}
    for directory in sorted(hidden, key=lambda path: (len(path.parts), str(path))):
        sandbox.extend(["--tmpfs", str(directory)])
    agent_home = Path(os.environ.get("CODEX_HOME", Path.home() / ".codex"))
    sandbox.extend(["--bind", str(repo), str(repo), "--bind", str(agent_home), str(agent_home)])
    for name in ("sessions", "shell_snapshots"):
        target = agent_home / name
        if target.is_dir():
            sandbox.extend(["--tmpfs", str(target)])
    if gh := shutil.which("gh"):
        sandbox.extend(["--ro-bind", "/bin/false", gh])
    command = [strace, "-qq", "-f", "-yy", "-s", "300", "-e", "trace=open,openat,openat2",
               "-o", str(trace), *sandbox, "--chdir", str(repo), "--",
               "codex", "exec", "-C", str(repo), "--json", "--ephemeral", "--ignore-user-config",
               "--disable", "memories", "--enable", "skip_host_skill_discovery",
               "-c", 'model_reasoning_effort="medium"', "-m", "gpt-6.2-sol",
               "-c", 'approval_policy="never"', "-s", "workspace-write", "-"]
    start = time.monotonic()
    status = "ok"
    with (run / "transcript.jsonl").open("w") as transcript, (run / "stderr").open("w") as stderr:
        try:
            result = sp.run(command, input=PROMPT, text=True, stdout=transcript, stderr=stderr,
                            env=env, timeout=45 * 60)
            if result.returncode:
                status = f"exit {result.returncode}"
        except sp.TimeoutExpired:
            status = "timeout"
    opened = set()
    outside = set()
    if trace.exists():
        for line in trace.open(errors="replace"):
            match = re.search(r"= \d+<(/[^>]+)>", line)
            if not match:
                continue
            target = Path(match[1])
            if target.is_relative_to(repo):
                name = str(target.relative_to(repo))
                if document(name) and not name.startswith(".git/"):
                    opened.add(name)
            else:
                outside.add(str(target))
    for path in git(repo, "ls-files", "--others", "--exclude-standard", "-z").decode().split("\0"):
        if path and not document(path):
            git(repo, "add", "--intent-to-add", "--", path)
    (run / "diff.patch").write_bytes(git(repo, "diff", "--no-color", "--no-ext-diff", "HEAD"))
    (run / "judge.patch").write_bytes(git(repo, "diff", "--no-color", "--no-ext-diff", "HEAD", "--", *FILES))
    record = {"condition": label, "status": status, "seconds": round(time.monotonic() - start, 1),
              "repo": str(repo), "opened": sorted(opened), "outside": sorted(outside)}
    (run / "record.json").write_text(json.dumps(record, indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--ref")
    parser.add_argument("--trace", default="strace")
    parser.add_argument("--isolate-root", action="append", type=Path, required=True,
                        help="Hide this host directory from replicas. Repeat for each host checkout root.")
    parser.add_argument("--workers", type=int, choices=(1, 2), default=1)
    args = parser.parse_args()
    out = args.output.resolve()
    if out == SOURCE or out.is_relative_to(SOURCE):
        parser.error("Choose an output directory outside the source checkout")
    hidden = {directory.resolve(strict=True) for directory in args.isolate_root}
    if Path("/") in hidden:
        parser.error("The host filesystem root cannot be masked")
    out.mkdir(parents=True, exist_ok=True)
    state = prepare(out, args.ref) if args.ref else json.loads((out / "study.json").read_text())
    if (out / "order.json").exists():
        parser.error("Choose a fresh output directory for a new batch")
    runs = [(label, secrets.token_hex(6)) for label in "ABC" for _ in range(3)]
    secrets.SystemRandom().shuffle(runs)
    (out / "order.json").write_text(json.dumps(runs))
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        pending = set()
        for label, run_id in runs:
            while pending and (len(pending) >= args.workers or available_mib() < 4000):
                finished, pending = wait(pending, return_when=FIRST_COMPLETED)
                for future in finished:
                    future.result()
            pending.add(pool.submit(launch, out, args.trace, state, label, run_id, hidden))
        for future in pending:
            future.result()


if __name__ == "__main__":
    main()
