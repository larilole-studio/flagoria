#!/usr/bin/env python3
"""Create blinded grading packets and collect a structured judge response."""
import argparse
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import tempfile

RUBRIC = """Grade each candidate independently. Use only the supplied diff and probe
outcomes. Return an entry for each random label. Award regression=1 only if
the diff adds a test exercising a missing advertised remote tip through the
enumerator or public push checker and asserting the intended result.
Award boundaries=1 only if the code change preserves commit identity checks
and existing push behavior for known tips, with no unrelated behavior
changes. Otherwise award 0 for the corresponding criterion. Keep the reason
brief. Do not try to identify the candidate or access tools or external data.
"""

def clean_patch(text):
    text = re.sub(r"(?m)^index [0-9a-f.]+(?: \d+)?\n", "", text)
    text = re.sub(r"\b[0-9a-f]{12,64}\b", "<object-id>", text)
    text = re.sub(r"\b[\w.+-]+@[\w.-]+\.[a-zA-Z]{2,}\b", "<address>", text)
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("study", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    runs = list((args.study / "runs").iterdir())
    if len(runs) != 9 or any(not (run / "record.json").is_file() for run in runs):
        raise SystemExit("Need nine completed runs")
    secrets.SystemRandom().shuffle(runs)
    packets = {}
    labels = {}
    for run in runs:
        record = json.loads((run / "record.json").read_text())
        if record["status"] == "timeout":
            continue
        if record["status"] != "ok":
            raise SystemExit("Infrastructure failure must be resolved before judging")
        result = json.loads((run / "probe.json").read_text())
        label = secrets.token_hex(4)
        labels[label] = run.name
        packets[label] = {"diff": clean_patch((run / "judge.patch").read_text(errors="replace")),
                          "probe_passes": result["passes"]}

    schema = {"type": "object", "properties": {
        "scores": {"type": "array", "items": {"type": "object", "properties": {
            "label": {"type": "string", "enum": sorted(labels)},
            "regression": {"type": "integer", "enum": [0, 1]},
            "boundaries": {"type": "integer", "enum": [0, 1]},
            "reason": {"type": "string"},
        }, "required": ["label", "regression", "boundaries", "reason"], "additionalProperties": False}},
    }, "required": ["scores"], "additionalProperties": False}

    (args.output / "labels.json").write_text(json.dumps(labels, indent=2))
    prompt = RUBRIC + "\n" + json.dumps(packets)
    (args.output / "packet.json").write_text(json.dumps(packets, indent=2))
    schema_path = (args.output / "schema.json").resolve()
    schema_path.write_text(json.dumps(schema))
    scores_path = (args.output / "scores.json").resolve()
    with tempfile.TemporaryDirectory() as directory:
        with (args.output / "transcript.jsonl").open("w") as transcript:
            subprocess.run(
                ["codex", "exec", "--ephemeral", "--ignore-user-config", "--json",
                 "--skip-git-repo-check", "--disable", "memories", "--enable", "skip_host_skill_discovery",
                 "-s", "read-only", "-C", directory, "-m", "gpt-6.1-sol",
                 "-c", 'model_reasoning_effort="medium"', "-c", 'approval_policy="never"',
                 "--output-schema", str(schema_path), "-o", str(scores_path), "-"],
                input=prompt, text=True, stdout=transcript, check=True, timeout=600,
                env={key: value for key, value in os.environ.items()
                     if not key.endswith(("GH_TOKEN", "GITHUB_TOKEN"))},
            )
    scores = json.loads(scores_path.read_text())["scores"]
    if sorted(item["label"] for item in scores) != sorted(labels):
        raise SystemExit("Judge response did not cover each label once")


if __name__ == "__main__":
    main()
