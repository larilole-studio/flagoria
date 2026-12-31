#!/usr/bin/env python3
"""Exercise the updater against fixture releases and a loopback version offer."""

import base64
from datetime import timedelta
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
from threading import Thread
import unittest
from unittest.mock import Mock, patch


UPDATER = Path(__file__).resolve().parents[1] / "deploy" / "flagoria-update.py"
PREVIOUS_TAG = "v1.4.0-test.51"
TARGET_TAG = "v1.4.0-test.52"


class VersionOffer(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        key = self.headers["Sec-WebSocket-Key"].encode("ascii")
        accept = hashlib.sha1(key + b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest()
        self.send_response_only(101)
        self.send_header("Connection", "Upgrade")
        self.send_header("Upgrade", "websocket")
        self.send_header("Sec-WebSocket-Accept", base64.b64encode(accept).decode("ascii"))
        self.end_headers()
        try:
            self.wfile.write(b"\x82\x04\x02\x00\x00\x00")
            offer = b"\x07\x00Flagoria build " + self.server.version.encode("ascii")
            self.wfile.write(bytes((0x82, len(offer))) + offer)
        except (BrokenPipeError, ConnectionResetError):
            pass
        self.close_connection = True


class UpdaterTest(unittest.TestCase):
    def test_bad_release_metadata_stops_before_starting_candidate(self):
        updater = runpy.run_path(str(UPDATER))
        deploy = updater["deploy"]
        for environment in ({}, {"FLAGORIA_BUILD_VERSION": ""},
                            {"FLAGORIA_BUILD_VERSION": "dev"}, {"FLAGORIA_BUILD_VERSION": PREVIOUS_TAG}):
            with self.subTest(environment=environment):
                config = {"services": {"dedicated": {"environment": environment, "ports": [{
                    "host_ip": "127.0.0.1", "protocol": "tcp", "published": 9786, "target": 9786,
                }]}}}
                command = Mock(return_value=json.dumps(config))
                with patch.dict(deploy.__globals__, git=Mock(), run=command, wait_until_healthy=Mock()):
                    with self.assertRaisesRegex(ValueError, "build version"):
                        deploy("target", TARGET_TAG)
                    self.assertEqual(command.call_count, 1)

    def run_release(self, failure=None):
        updater = runpy.run_path(str(UPDATER))
        update = updater["update"]
        releases = [
            updater["Release"](PREVIOUS_TAG, "2026-01-01T00:00:00Z", True),
            updater["Release"](TARGET_TAG, "2026-01-02T00:00:00Z", True),
        ]
        compose_calls = []
        deployments = []
        offers = []

        with tempfile.TemporaryDirectory() as scratch, HTTPServer(("127.0.0.1", 0), VersionOffer) as server:
            state = Path(scratch) / "deployment.json"
            thread = Thread(target=server.serve_forever, kwargs={"poll_interval": 0.01})
            thread.start()
            current_commit = "previous"

            preflights = []

            def fixture_preflight(service, tag, env):
                self.assertEqual(service["environment"]["FLAGORIA_BUILD_VERSION"], tag)
                self.assertEqual(env["FLAGORIA_BUILD_VERSION"], tag)
                preflights.append((current_commit, tag))
                if current_commit == "target" and failure == "preflight":
                    raise RuntimeError("fixture client did not enter the world")

            def fixture_command(args, **kwargs):
                nonlocal current_commit
                if args[0] == "git":
                    command = args[1:]
                    result = {
                        ("rev-parse", "--show-prefix"): "",
                        ("rev-parse", "--abbrev-ref", "HEAD"): "HEAD",
                        ("status", "--porcelain", "--untracked-files=no"): "",
                        ("rev-parse", "HEAD"): current_commit,
                        ("tag", "--points-at", "HEAD"): PREVIOUS_TAG,
                        ("fetch", "--tags", "origin"): "",
                        ("rev-parse", "--verify", f"refs/tags/{TARGET_TAG}^{{commit}}"): "target",
                    }
                    if command[:3] == ("checkout", "--detach", "--no-overwrite-ignore"):
                        current_commit = command[3]
                        output = ""
                    else:
                        output = result[command]
                elif args[:2] == ("docker", "compose"):
                    version = (kwargs.get("env") or os.environ).get("FLAGORIA_BUILD_VERSION", "stale-dotenv")
                    compose_calls.append((current_commit, version))
                    outputs = {
                        "config": json.dumps({"services": {"dedicated": {
                            "environment": {"FLAGORIA_BUILD_VERSION": version},
                            "ports": [{"host_ip": "127.0.0.1", "protocol": "tcp", "published": server.server_port}],
                        }}}),
                        "build": "",
                        "up": "",
                        "ps": "fixture-container",
                    }
                    output = outputs[args[6]]
                    if args[6] == "up":
                        self.assertEqual(preflights[-1], (current_commit, version))
                        deployments.append((current_commit, version))
                        server.version = "dev" if current_commit == "target" and failure == "live" else version
                        offers.append(server.version)
                else:
                    self.assertEqual(args[:2], ("docker", "inspect"))
                    output = '{"Status":"running"}'
                return subprocess.CompletedProcess(args, 0, stdout=output)

            try:
                with (
                    patch.dict(update.__globals__, published_releases=lambda: releases,
                               release_preflight=fixture_preflight, HEALTH_TIMEOUT_SECONDS=3),
                    patch.dict(os.environ, FLAGORIA_BUILD_VERSION="stale-process-version"),
                    patch("subprocess.run", side_effect=fixture_command),
                ):
                    update(state, "test", timedelta(0))
                    if failure:
                        with self.assertRaisesRegex(RuntimeError, f"restored {PREVIOUS_TAG}"):
                            update(state, "test", timedelta(0))
                    else:
                        update(state, "test", timedelta(0))
                saved = json.loads(state.read_text())
                self.assertFalse(saved["rollback_pending"])
                self.assertEqual(saved["tag"], PREVIOUS_TAG if failure else TARGET_TAG)
                extra_calls = [("target", TARGET_TAG)] * 2 if failure == "preflight" else []
                self.assertEqual(compose_calls, extra_calls + [
                    deployment for deployment in deployments for _ in range(4)
                ])
                return preflights, offers
            finally:
                server.shutdown()
                thread.join()

    def test_deploy_uses_release_tag_and_checks_running_server(self):
        self.assertEqual(self.run_release(), ([("target", TARGET_TAG)], [TARGET_TAG]))

    def test_wrong_server_version_rolls_back_with_previous_tag(self):
        self.assertEqual(
            self.run_release("live"),
            ([("target", TARGET_TAG), ("previous", PREVIOUS_TAG)], ["dev", PREVIOUS_TAG]),
        )

    def test_failed_preflight_restores_previous_release_with_its_tag(self):
        self.assertEqual(
            self.run_release("preflight"),
            ([("target", TARGET_TAG), ("previous", PREVIOUS_TAG)], [PREVIOUS_TAG]),
        )


if __name__ == "__main__":
    unittest.main()
