#!/usr/bin/env python3
"""Print a file once per session, then summarize unchanged reads.

Run ``python3 tools/file_map.py PATH`` within one POSIX login or terminal
session. For sessions spanning separate shells, set FLAGORIA_FILE_MAP or pass
``--map`` with the same scratch file path on each call. Start each session
with a new path and remove the map and adjacent lock when it ends.
The map stores metadata and a SHA-256 digest. Repeat calls check the file on
disk and suppress its body when both the timestamp and digest match.
"""

from __future__ import annotations

import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import stat
import sys
import tempfile


def default_map() -> Path:
    directory = Path(tempfile.gettempdir()) / f"flagoria-file-map-{os.getuid()}-{os.getsid(0)}"
    directory.mkdir(mode=0o700, exist_ok=True)
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError(f"session map directory is not private: {directory}")
    return directory / "map.json"


def load_map(path: Path) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    if not isinstance(data, dict):
        raise ValueError(f"expected a JSON object in {path}")
    return data


def save_map(path: Path, entries: dict) -> None:
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as temp:
        temp_path = Path(temp.name)
        try:
            json.dump(entries, temp)
            temp.close()
            temp_path.replace(path)
        finally:
            temp_path.unlink(missing_ok=True)


def file_metadata(info: os.stat_result) -> dict:
    return {"size": info.st_size, "mtime_ns": info.st_mtime_ns}


def read_once(path: Path, map_path: Path) -> None:
    path = path.resolve(strict=True)
    map_path = map_path.resolve()
    lock_path = map_path.with_name(map_path.name + ".lock")
    if path in (map_path, lock_path.resolve()):
        raise ValueError("input must be separate from the map and its lock")
    key = str(path)

    # Keep the lookup and update together across processes sharing a map.
    with lock_path.open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        entries = load_map(map_path)
        if not path.is_file():
            raise ValueError(f"expected a regular file: {path}")
        with path.open("rb") as source:
            before = os.fstat(source.fileno())
            entry = {**file_metadata(before), "read": True}
            previous = entries.get(key)
            if isinstance(previous, dict) and all(previous.get(k) == v for k, v in entry.items()):
                digest = hashlib.sha256()
                for chunk in iter(lambda: source.read(65536), b""):
                    digest.update(chunk)
                if digest.hexdigest() == previous.get("sha256"):
                    check_snapshot(path, before)
                    print(f"Already read (unchanged, {before.st_size} bytes): {path}")
                    return
                source.seek(0)

            contents = source.read()
            check_snapshot(path, before)

        sys.stdout.buffer.write(contents)
        sys.stdout.buffer.flush()
        entry["sha256"] = hashlib.sha256(contents).hexdigest()
        entries[key] = entry
        save_map(map_path, entries)


def check_snapshot(path: Path, before: os.stat_result) -> None:
    after = path.stat()
    if (
        not os.path.samestat(before, after)
        or before.st_ctime_ns != after.st_ctime_ns
        or file_metadata(before) != file_metadata(after)
    ):
        raise ValueError(f"file changed during the read, retry: {path}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("path", type=Path)
    parser.add_argument("--map", type=Path, help="session map path (overrides FLAGORIA_FILE_MAP)")
    args = parser.parse_args()
    try:
        map_env = os.environ.get("FLAGORIA_FILE_MAP")
        map_path = args.map or (Path(map_env) if map_env else default_map())
        read_once(args.path, map_path)
    except (OSError, ValueError) as error:
        print(f"file_map: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
