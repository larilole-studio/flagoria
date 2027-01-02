#!/usr/bin/env python3
"""Exercise admitted WebSocket sessions through a loopback frame relay (Linux)."""

import argparse
import asyncio
from collections import Counter
from contextlib import AsyncExitStack, closing, suppress
import json
import os
from pathlib import Path
import socket
import tempfile
import time

CLIENT_INTERVAL = 1.0
SERVER_INTERVAL = 2.0
IO_WATCHDOG = 12
STARTUP_WATCHDOG = 35
PING, PONG = 9, 10


class Events(asyncio.Event):
    async def until(self, condition, failure, seconds=IO_WATCHDOG):
        try:
            async with asyncio.timeout(seconds):
                while not (result := condition()):
                    self.clear()
                    await self.wait()
                return result
        except TimeoutError:
            raise AssertionError(failure) from None


class Relay:
    def __init__(self, events):
        self.events = events
        self.quiet = False
        self.armed = False
        self.blackhole = False
        self.pending = set()
        self.pongs = Counter()
        self.dropped_ping = {}
        self.eof = {}

    async def pump(self, reader, writer, direction):
        try:
            writer.write(await reader.readuntil(b"\r\n\r\n"))
            await writer.drain()
            while True:
                header = await reader.readexactly(2)
                opcode = header[0] & 15
                length = header[1] & 127
                extension = await reader.readexactly({126: 2, 127: 8}.get(length, 0))
                if extension:
                    length = int.from_bytes(extension, "big")
                body = await reader.readexactly(length + (4 if header[1] & 128 else 0))
                if self.armed and direction == 0 and opcode == PING and 1 not in self.pending:
                    self.blackhole = True
                if self.blackhole:
                    if opcode == PING:
                        self.dropped_ping.setdefault(direction, time.monotonic())
                        self.events.set()
                    continue
                if self.quiet and opcode < 8:
                    continue
                # Update before drain so the opposite pump sees the frame in flight.
                if opcode == PING:
                    self.pending.add(direction)
                elif opcode == PONG:
                    self.pending.discard(1 - direction)
                    if self.quiet:
                        self.pongs[1 - direction] += 1
                writer.write(header + extension + body)
                await writer.drain()
                self.events.set()
        except (asyncio.IncompleteReadError, ConnectionResetError):
            self.eof[direction] = time.monotonic()
            self.events.set()

    async def connect(self, client_reader, client_writer, port):
        try:
            server_reader, server_writer = await asyncio.open_connection("127.0.0.1", port)
            try:
                async with asyncio.TaskGroup() as tasks:
                    tasks.create_task(self.pump(client_reader, server_writer, 0))
                    tasks.create_task(self.pump(server_reader, client_writer, 1))
                # Keep both relay sockets open until teardown, even after an
                # endpoint closes. Never propagate TCP EOF to the opposite peer.
                await asyncio.Future()
            finally:
                server_writer.close()
        finally:
            client_writer.close()


async def probe(stack, work, name, port, interval, events, *args):
    output = work / f"{name}.json"
    env = os.environ.copy()
    env["FLAGORIA_SERVER_REQUIRE_INVITE"] = "0"
    for key in ("DATA", "CONFIG", "CACHE"):
        env[f"XDG_{key}_HOME"] = str(work / name / key.lower())
    process = await asyncio.create_subprocess_exec(
        env.get("GODOT", "godot"), "--headless", "--path", ".", "--max-fps", "60",
        "--script", "res://tests/late_join_probe.gd", "--", "--websocket",
        f"--heartbeat={interval}", f"--port={port}", f"--out={output}", *args,
        env=env, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT,
    )
    reports = {}

    async def read_reports():
        with (work / f"{name}.log").open("wb") as log:
            async for line in process.stdout:
                log.write(line)
                if line.startswith(b"HEARTBEAT "):
                    report = json.loads(line.removeprefix(b"HEARTBEAT "))
                    reports[report["event"]] = report["data"]
                    reports["errors"] = report["errors"]
                    events.set()

    reader = asyncio.create_task(read_reports())

    async def stop():
        if process.returncode is None:
            with suppress(ProcessLookupError):
                process.kill()
        await reader
        await process.wait()

    stack.push_async_callback(stop)
    return reports, output


async def session(work, upstream, host, suspended, events):
    name = "suspended" if suspended else "foreground"
    relay = Relay(events)
    links = []

    def accept(reader, writer):
        links.append(asyncio.create_task(relay.connect(reader, writer, upstream)))

    async with AsyncExitStack() as stack:
        listener = await asyncio.start_server(accept, "127.0.0.1", 0)
        await stack.enter_async_context(listener)
        port = listener.sockets[0].getsockname()[1]
        client, output = await probe(stack, work, name, port, CLIENT_INTERVAL, events)
        try:
            def admitted():
                peer = client.get("ready", {}).get("id", 0)
                if peer > 1 and all(
                    str(peer) in state.get("players", ()) and socket_id in state.get("intervals", {})
                    for state, socket_id in (
                        (client.get("state", {}), "1"), (host.get("state", {}), str(peer))
                    )
                ):
                    return peer

            peer = await events.until(admitted, f"{name}: client never joined", STARTUP_WATCHDOG)
            assert len(links) == 1, f"{name}: unexpected relay reconnect"
            assert client["state"]["intervals"]["1"] == 25, client
            assert host["state"]["intervals"][str(peer)] == 25, host
            relay.quiet = True

            def quiet_heartbeat():
                assert admitted() == peer and not relay.eof, f"{name}: quiet session disconnected"
                return all(relay.pongs[direction] >= 2 for direction in (0, 1))

            await events.until(quiet_heartbeat, f"{name}: missing quiet ping/pong: {relay.pongs}")
            relay.armed = True
            await events.until(lambda: relay.blackhole, f"{name}: no client ping to drop")
            if suspended:
                Path(f"{output}.silence").touch()
                paused = await events.until(lambda: client.get("paused"), "client did not pause")
                assert paused["open"] and 0 not in relay.eof, "client socket closed before suspension"

            def server_cleared():
                state = host["state"]
                return peer not in state["live"] and str(peer) not in state["players"]

            await events.until(server_cleared, f"{name}: server retained the player or peer")
            if suspended:
                assert 0 not in relay.eof, "client socket closed while suspended"
                # With no outstanding server ping at cutoff, the server's longer
                # interval makes its cleanup an event past the client's deadline.
                assert time.monotonic() > relay.dropped_ping[0] + CLIENT_INTERVAL
                Path(f"{output}.resume").touch()
                first_poll = await events.until(
                    lambda: client.get("first_poll"), "client did not poll on resume"
                )
                assert first_poll == {"was_open": True, "closed": True}, (
                    f"first eligible poll did not close the open client socket: {first_poll}"
                )

            rejoin = await events.until(lambda: client.get("rejoin"), f"{name}: no Rejoin result")
            assert rejoin["offered"] and not client["errors"], client
            await events.until(lambda: len(relay.eof) == 2, f"{name}: endpoint sockets still open")
            for direction, interval in enumerate((CLIENT_INTERVAL, SERVER_INTERVAL)):
                assert direction in relay.dropped_ping, f"{name}: socket closed before a dropped ping"
                elapsed = relay.eof[direction] - relay.dropped_ping[direction]
                # Relay timestamps trail the native poll by scheduling/loopback latency.
                assert elapsed >= interval - 0.1, f"{name}: socket closed early ({elapsed:.3f}s)"
            assert len(links) == 1 and not links[0].done(), f"{name}: relay ended or reconnected"
            print(f"PASS {name}: both native intervals 25 s, quiet ping/pong and silent cleanup")
        except Exception:
            print(f"{name} relay: {relay.pongs=}, {relay.dropped_ping=}, {relay.eof=}")
            print(f"{name} client: {client}")
            print(f"{name} host: {host}")
            raise
        finally:
            for link in links:
                link.cancel()
            await asyncio.gather(*links, return_exceptions=True)


async def main(outage_only):
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="websocket-heartbeat-") as temp:
        work = Path(temp)
        with closing(socket.socket()) as port_picker:
            port_picker.bind(("127.0.0.1", 0))
            port = port_picker.getsockname()[1]
        events = Events()
        try:
            async with AsyncExitStack() as stack:
                host, _ = await probe(
                    stack, work, "host", port, SERVER_INTERVAL, events, "--dedicated", "--island-homes"
                )
                await events.until(
                    lambda: host.get("ready", {}).get("id") == 1,
                    "server never started",
                    STARTUP_WATCHDOG,
                )
                async with asyncio.TaskGroup() as cases:
                    cases.create_task(session(work, port, host, False, events))
                    if not outage_only:
                        cases.create_task(session(work, port, host, True, events))
        except BaseException:
            for log in sorted(work.glob("*.log")):
                print(f"--- {log.name}\n{log.read_text()[-4000:]}")
            raise
    summary = f"WebSocket heartbeat fixture took {time.monotonic() - started:.1f} s."
    print(summary)
    if path := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(path, "a") as step_summary:
            print(summary, file=step_summary)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--outage-only", action="store_true", help="run the foreground drop only")
    asyncio.run(main(parser.parse_args().outage_only))
