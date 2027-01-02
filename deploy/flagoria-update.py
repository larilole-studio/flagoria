#!/usr/bin/env python3
"""Update a dedicated server checkout from published GitHub releases."""

import argparse
import base64
from dataclasses import asdict, dataclass, replace
from datetime import datetime, timedelta, timezone
import fcntl
import hashlib
import http.client
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
from urllib.request import Request, urlopen
from uuid import uuid4


RELEASES_URL = "https://api.github.com/repos/larilole-studio/flagoria/releases"
COMPOSE = ("docker", "compose", "-f", "docker-compose.yml", "-f", "docker-compose.websocket.yml")
HEALTH_TIMEOUT_SECONDS = 60
BUILD_TIMEOUT_SECONDS = 1200
PROBE = Path(__file__).resolve().with_name("release-join-probe.gd")
WEBSOCKET_GUID = b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
ERRORS = (OSError, ValueError, KeyError, TypeError, RuntimeError, subprocess.SubprocessError)


@dataclass(frozen=True)
class Release:
    tag: str
    published_at: str
    prerelease: bool


@dataclass(frozen=True)
class Deployment:
    tag: str
    commit: str
    published_at: str
    deployed_at: str
    last_attempt_at: str
    rollback_pending: bool = False


def now():
    return datetime.now(timezone.utc)


def timestamp(value):
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def run(*args, capture=True, timeout=30, env=None):
    return subprocess.run(
        args, check=True, text=True, stdout=subprocess.PIPE if capture else None,
        timeout=timeout, env=env,
    ).stdout


def git(*args):
    return run("git", *args).strip()


def published_releases():
    releases = []
    page = 1
    while True:
        request = Request(
            f"{RELEASES_URL}?per_page=100&page={page}",
            headers={"Accept": "application/vnd.github+json"},
        )
        with urlopen(request, timeout=15) as response:
            for entry in json.load(response):
                if not entry["draft"] and entry["published_at"]:
                    releases.append(Release(
                        entry["tag_name"], entry["published_at"], entry["prerelease"],
                    ))
            if 'rel="next"' not in response.headers.get("Link", ""):
                return releases
        page += 1


def write_state(path, deployment):
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as handle:
        scratch = Path(handle.name)
        try:
            json.dump(asdict(deployment), handle, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
            scratch.replace(path)
        finally:
            scratch.unlink(missing_ok=True)


def read_binary_frame(stream):
    header = stream.read(2)
    if len(header) != 2 or header[0] != 0x82 or header[1] > 125:
        raise ValueError("expected a short, unmasked binary WebSocket frame")
    payload = stream.read(header[1])
    if len(payload) != header[1]:
        raise ValueError("incomplete WebSocket frame")
    return payload


def websocket_build_version(port):
    key = base64.b64encode(os.urandom(16)).decode("ascii")
    accept = base64.b64encode(hashlib.sha1(key.encode("ascii") + WEBSOCKET_GUID).digest()).decode("ascii")
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=2)
    try:
        connection.request("GET", "/", headers={
            "Connection": "Upgrade",
            "Upgrade": "websocket",
            "Sec-WebSocket-Version": "13",
            "Sec-WebSocket-Key": key,
        })
        with connection.getresponse() as response:
            connection_tokens = response.getheader("Connection", "").lower().split(",")
            if not (
                response.status == 101
                and response.getheader("Upgrade", "").lower() == "websocket"
                and "upgrade" in (token.strip() for token in connection_tokens)
                and response.getheader("Sec-WebSocket-Accept") == accept
            ):
                return None
            # Keep the HTTP parser's buffered stream, which may already hold
            # the frames after the 101 response. HTTPResponse.read() stops at 101.
            stream = response.fp
            # Godot sends the four-byte peer ID, then its SceneMultiplayer auth offer.
            if len(read_binary_frame(stream)) != 4:
                return None
            offer = read_binary_frame(stream)
            prefix = b"\x07\x00Flagoria build "  # NETWORK_COMMAND_SYS, SYS_COMMAND_AUTH
            if offer.startswith(prefix):
                return offer[len(prefix):].decode("utf-8")
    finally:
        connection.close()


def wait_until_healthy(port, tag, env):
    deadline = time.monotonic() + HEALTH_TIMEOUT_SECONDS
    while time.monotonic() < deadline:
        container = run(*COMPOSE, "ps", "--quiet", "dedicated", timeout=5, env=env).strip()
        if container:
            status = json.loads(run("docker", "inspect", "--format", "{{json .State}}", container, timeout=5))
            if status["Status"] == "running" and status.get("Health", {}).get("Status", "healthy") == "healthy":
                try:
                    reported_tag = websocket_build_version(port)
                except (OSError, ValueError, http.client.HTTPException):
                    reported_tag = None
                if reported_tag is not None:
                    if reported_tag != tag:
                        raise RuntimeError(f"dedicated server reports {reported_tag!r}, expected {tag!r}")
                    return
        time.sleep(1)
    raise RuntimeError(f"dedicated container failed to offer build {tag!r} over WebSocket on port {port}")


def release_service(tag, env, allow_dev=False):
    config = json.loads(run(*COMPOSE, "config", "--format", "json", env=env))
    service = config["services"]["dedicated"]
    version = (service.get("environment") or {}).get("FLAGORIA_BUILD_VERSION")
    if not tag or tag != tag.strip() or (tag == "dev" and not allow_dev) or version != tag:
        raise ValueError(f"dedicated Compose build version {version!r} does not match allowed build {tag!r}")
    return service


def release_preflight(service, tag, env):
    if not PROBE.is_file():
        raise RuntimeError("install release-join-probe.gd next to the updater")
    project = f"flagoria-preflight-{uuid4().hex}"
    compose = (*COMPOSE, "--project-name", project)
    server = f"{project}-server"
    client = f"{project}-client"
    port = int(service["ports"][0]["target"])
    try:
        run(*compose, "run", "--detach", "--rm", "--no-deps", "--use-aliases", "--name", server,
            "--env", "FLAGORIA_SERVER_PASSWORD=", "--env", "FLAGORIA_SERVER_REQUIRE_INVITE=0",
            "--env", "FLAGORIA_SAVE_FILE=/tmp/flagoria-preflight-world.json", "dedicated", env=env)
        deadline = time.monotonic() + HEALTH_TIMEOUT_SECONDS
        while time.monotonic() < deadline:
            if f"Dedicated server listening on WebSocket port {port}" in run("docker", "logs", server, timeout=5):
                break
            time.sleep(0.5)
        else:
            raise RuntimeError(f"disposable server failed to listen for build {tag!r}")
        run(*compose, "run", "--rm", "--no-deps", "-T", "--name", client, "--entrypoint", "godot",
            "--volume", f"{PROBE}:/tmp/release-join-probe.gd:ro", "dedicated",
            "--headless", "--path", "/opt/flagoria", "--script", "/tmp/release-join-probe.gd",
            "--", f"ws://dedicated:{port}", tag, capture=False, timeout=HEALTH_TIMEOUT_SECONDS, env=env)
    finally:
        try:
            subprocess.run(("docker", "rm", "-f", client, server), timeout=15,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        finally:
            run(*compose, "down", "--volumes", "--remove-orphans", capture=False, env=env)


def deploy(commit, tag):
    git("checkout", "--detach", "--no-overwrite-ignore", commit)
    env = dict(os.environ, FLAGORIA_BUILD_VERSION=tag)
    service = release_service(tag, env)
    ports = service["ports"]
    if len(ports) != 1 or ports[0].get("host_ip") != "127.0.0.1" or ports[0].get("protocol") != "tcp":
        raise RuntimeError("dedicated Compose service must publish one TCP port on 127.0.0.1")
    port = int(ports[0]["published"])
    if not 1 <= port <= 65535:
        raise ValueError("dedicated Compose service needs a fixed published port")
    run(*COMPOSE, "build", "dedicated", capture=False, timeout=BUILD_TIMEOUT_SECONDS, env=env)
    release_preflight(service, tag, env)
    run(*COMPOSE, "up", "-d", "--no-build", capture=False, timeout=BUILD_TIMEOUT_SECONDS, env=env)
    wait_until_healthy(port, tag, env)


def rollback(path, previous):
    print(f"Rolling back to {previous.tag} ({previous.commit})", flush=True)
    deploy(previous.commit, previous.tag)
    restored_at = now().isoformat()
    restored = replace(previous, deployed_at=restored_at, last_attempt_at=restored_at, rollback_pending=False)
    write_state(path, restored)
    print(f"Rollback restored {restored.tag} at {restored_at}", flush=True)


def update(path, channel, interval):
    if git("rev-parse", "--show-prefix") or git("rev-parse", "--abbrev-ref", "HEAD") != "HEAD":
        raise RuntimeError("run from the root of a detached deployment checkout")
    if git("status", "--porcelain", "--untracked-files=no"):
        raise RuntimeError("deployment checkout has tracked changes")

    current_commit = git("rev-parse", "HEAD")
    if path.exists():
        previous = Deployment(**json.loads(path.read_text(encoding="utf-8")))
        if previous.rollback_pending:
            rollback(path, previous)
            return
        if current_commit != previous.commit:
            raise RuntimeError(f"checkout differs from the recorded deployment at {previous.tag}")
        if now() < timestamp(previous.last_attempt_at) + interval:
            return

    releases = published_releases()
    if not path.exists():
        tags_at_head = set(git("tag", "--points-at", "HEAD").splitlines())
        baseline = [release for release in releases if release.tag in tags_at_head]
        if len(baseline) != 1:
            raise RuntimeError("start from exactly one published tag matching the running deployment")
        release = baseline[0]
        recorded_at = now().isoformat()
        previous = Deployment(release.tag, current_commit, release.published_at, recorded_at, recorded_at)
        write_state(path, previous)
        print(f"Recorded existing deployment {previous.tag} at {recorded_at}", flush=True)
        return

    candidates = [
        release for release in releases
        if (channel == "test" or not release.prerelease)
        and release.tag != previous.tag
        and timestamp(release.published_at) > timestamp(previous.published_at)
    ]
    if not candidates:
        return
    target = max(candidates, key=lambda release: timestamp(release.published_at))
    git("fetch", "--tags", "origin")
    commit = git("rev-parse", "--verify", f"refs/tags/{target.tag}^{{commit}}")
    write_state(path, replace(previous, last_attempt_at=now().isoformat(), rollback_pending=True))
    print(f"Deploying {target.tag} ({commit}) over {previous.tag}", flush=True)
    try:
        deploy(commit, target.tag)
        deployed_at = now().isoformat()
        write_state(path, Deployment(target.tag, commit, target.published_at, deployed_at, deployed_at))
    except ERRORS as error:
        print(f"Deployment of {target.tag} failed: {error}", file=sys.stderr, flush=True)
        try:
            rollback(path, previous)
        except ERRORS as rollback_error:
            raise RuntimeError(f"rollback to {previous.tag} failed: {rollback_error}") from rollback_error
        raise RuntimeError(f"deployment of {target.tag} failed; restored {previous.tag}") from error
    print(f"Deployed {target.tag} at {deployed_at}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preflight", metavar="TAG", help="probe an already built dedicated image")
    parser.add_argument("--allow-dev", action="store_true", help="permit an explicit dev tag in preflight")
    args = parser.parse_args()
    if args.allow_dev and args.preflight is None:
        parser.error("--allow-dev requires --preflight")
    try:
        if args.preflight is not None:
            env = dict(os.environ)
            service = release_service(args.preflight, env, args.allow_dev)
            release_preflight(service, args.preflight, env)
            return 0
        channel = os.environ.get("FLAGORIA_UPDATE_CHANNEL", "test")
        if channel not in {"test", "stable"}:
            raise ValueError("FLAGORIA_UPDATE_CHANNEL must be test or stable")
        seconds = int(os.environ.get("FLAGORIA_UPDATE_MIN_INTERVAL_SECONDS", "1800"))
        if seconds < 0:
            raise ValueError("FLAGORIA_UPDATE_MIN_INTERVAL_SECONDS must be nonnegative")
        state_dir = Path(os.environ.get(
            "FLAGORIA_UPDATE_STATE_DIR", os.environ.get("STATE_DIRECTORY", "/var/lib/flagoria-updater"),
        ))
        state_dir.mkdir(parents=True, exist_ok=True)
        with (state_dir / "update.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            update(state_dir / "deployment.json", channel, timedelta(seconds=seconds))
    except ERRORS as error:
        print(f"flagoria-update: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
