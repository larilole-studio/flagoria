#!/usr/bin/env python3
"""Keep the debug-only tools out of gameplay dependencies and release exports."""

from configparser import ConfigParser
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
DEV_TOOLS = ROOT / "dev_tools"
BOOTSTRAP = """\tif OS.is_debug_build() and ResourceLoader.exists("res://dev_tools/install.gd"):
\t\tload("res://dev_tools/install.gd").install(self)
"""


def main() -> int:
    errors = []
    if not (DEV_TOOLS / "install.gd").is_file():
        errors.append("dev_tools/install.gd: debug tools entry point is missing")
    dependencies = [r"dev_tools[/\\]"]
    for path in DEV_TOOLS.rglob("*"):
        if path.suffix not in {".gd", ".uid", ".tscn", ".tres"}:
            continue
        content = path.read_text(encoding="utf-8")
        if path.suffix == ".gd":
            for name in re.findall(r"^class_name\s+(\w+)", content, re.M):
                dependencies.append(rf"\b{re.escape(name)}\b")
        elif path.suffix == ".uid":
            dependencies.append(re.escape(content.strip()))
        else:
            uid = re.search(r'uid="(uid://[^"]+)"', content.partition("\n")[0])
            if uid:
                dependencies.append(re.escape(uid[1]))
    forbidden = re.compile("|".join(dependencies))
    paths = subprocess.check_output(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard", "-z"], cwd=ROOT, text=True
    ).split("\0")
    for path in sorted(set(paths)):
        resource = ROOT / path
        if path.startswith(("dev_tools/", "tests/", "tools/", ".cursor/")):
            continue
        if resource.suffix not in {".gd", ".tscn", ".tres", ".godot"} or not resource.is_file():
            continue
        content = resource.read_text(encoding="utf-8")
        if path == "flagoria_main.gd":
            if content.count(BOOTSTRAP) != 1:
                errors.append(f"{path}: expected one debug-guarded tools bootstrap")
            content = content.replace(BOOTSTRAP, "\n" * BOOTSTRAP.count("\n"), 1)
        for number, line in enumerate(content.splitlines(), 1):
            match = forbidden.search(line)
            if match:
                errors.append(f"{path}:{number}: gameplay depends on debug tools ({match[0]})")

    config = ConfigParser(interpolation=None)
    config.read(ROOT / "export_presets.cfg", encoding="utf-8")
    presets = [section for section in config.sections() if re.fullmatch(r"preset\.\d+", section)]
    if not presets:
        errors.append("export_presets.cfg: no export presets found")
    for section in presets:
        exclusions = config[section].get("exclude_filter", "").strip('"').split(",")
        if "dev_tools/*" not in {item.strip() for item in exclusions}:
            errors.append(f"export_presets.cfg [{section}]: exclude dev_tools/* from release exports")

    for error in errors:
        print(error)
    if errors:
        return 1
    print("Dev tools boundary: ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
