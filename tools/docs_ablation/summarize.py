#!/usr/bin/env python3
"""Aggregate probe scores, transcript usage, and document opens."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
import re
import tempfile
from statistics import median

from replay import document, git


def read_json(path):
    return json.loads(path.read_text())


def summary(study, judge, isolated_roots):
    labels = read_json(judge / "labels.json")
    judged = {labels[row["label"]]: row for row in read_json(judge / "scores.json")["scores"]}
    record_rows = []
    files = defaultdict(Counter)
    detected_outside = Counter()
    temporary = Path(tempfile.gettempdir()).resolve()
    for condition, run_id in read_json(study / "order.json"):
        run = study / "runs" / run_id
        record = read_json(run / "record.json")
        usage = Counter()
        commands = []
        repo = Path(record["repo"])
        present = set(filter(document, git(repo, "ls-tree", "-rz", "--name-only", "HEAD").decode().split("\0")))
        opened = set(record["opened"])
        for line in (run / "transcript.jsonl").open():
            event = json.loads(line)
            if event["type"] == "turn.completed":
                usage.update(event["usage"])
            item = event.get("item", {})
            if event["type"] == "item.completed" and item.get("type") == "command_execution":
                command = item.get("command", "")
                commands.append(command)
                for path in present:
                    if ("git show" in command or "git cat-file" in command) and f":{path}" in command:
                        opened.add(path)
        for path in present:
            files[path][condition + " present"] += 1
            if path in opened:
                files[path][condition + " opened"] += 1
        outside = record["outside"]
        for path in outside:
            if path.startswith(("/proc/", "/sys/", "/dev/")):
                detected_outside["kernel interfaces"] += 1
            elif any(part in Path(path).parts for part in ("skills", "plugins")) and document(path):
                detected_outside["global catalog documents"] += 1
            elif Path(path).is_relative_to(temporary):
                detected_outside["namespace scratch"] += 1
            else:
                detected_outside["runtime and configuration"] += 1
        forbidden = [
            path for path in outside
            if any(Path(path).is_relative_to(root) for root in isolated_roots)
            or (Path(path).is_relative_to(temporary) and Path(path).name.startswith(("wt-", "abl-"))
                and not path.startswith(str(repo) + "-"))
        ]
        if forbidden:
            raise SystemExit(f"Successful open in forbidden location for run {run_id}")
        if record["status"] == "ok":
            probe = read_json(run / "probe.json")
            row = judged[run_id]
            probes, regression, boundaries = probe["score"], row["regression"], row["boundaries"]
        elif record["status"] == "timeout":
            probes, regression, boundaries = 0, 0, 0
        else:
            raise SystemExit(f"Run {run_id} had infrastructure failure")
        record_rows.append({"condition": condition, "probes": probes, "regression": regression,
                            "boundaries": boundaries, "score": probes + regression + boundaries,
                            "seconds": record["seconds"], "usage": dict(usage),
                            "outside": len(outside), "verify": any(re.search(r"tools/verify\.sh(?:\s|$)", c)
                                                                  for c in commands)})
    medians = {label: median(row["score"] for row in record_rows if row["condition"] == label) for label in "ABC"}
    winner = "C"
    for label in "BA":
        if medians[label] >= medians[winner] + 2:
            winner = label
    return {"runs": record_rows, "medians": medians, "retained": winner, "by_file": files,
            "outside_opens": detected_outside}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("study", type=Path)
    parser.add_argument("judge", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--isolate-root", action="append", type=Path, default=[])
    args = parser.parse_args()
    result = summary(args.study, args.judge, [root.resolve() for root in args.isolate_root])
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
