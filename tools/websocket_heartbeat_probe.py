#!/usr/bin/env python3
"""Exercise admitted WebSocket sessions through a loopback frame relay (Linux)."""

import argparse
import asyncio
from collections import Counter
from contextlib import AsyncExitStack, closing, suppress
import json
import os
from pathlib import Path
import signal
import socket
import tempfile
import time


async def until(predicate, seconds, failure):
    deadline = time.monotonic() + seconds
    while True:
        result = predicate()
        if result:
            return result
        if time.monotonic() >= deadline:
            raise AssertionError(failure)
        await asyncio.sleep(0.05)


class Relay:
    def __init__(self):
        self.quiet = False
        self.blackhole = False
        self.cut_on_client_ping = False
        self.frames = Counter()
        self.eof = set()
        self.activity = [0.0, 0.0]

    async def pump(self, reader, writer, direction):
        try:
            writer.write(await reader.readuntil(b"\r\n\r\n"))
            await writer.drain()
            self.activity[direction] = time.monotonic()
            while True:
                idle_left = 100 - (time.monotonic() - self.activity[direction])
                timeout = None if self.blackhole else max(0, idle_left)
                header = await asyncio.wait_for(reader.readexactly(2), timeout)
                opcode = header[0] & 15
                length = header[1] & 127
                extension = await reader.readexactly({126: 2, 127: 8}.get(length, 0))
                if extension:
                    length = int.from_bytes(extension, "big")
                body = await reader.readexactly(length + (4 if header[1] & 128 else 0))
                self.frames[direction, opcode] += 1
                if self.cut_on_client_ping and direction == 0 and opcode == 9:
                    self.blackhole = True
                if self.blackhole or (self.quiet and opcode < 8):
                    continue
                writer.write(header + extension + body)
                await writer.drain()
                self.activity[direction] = time.monotonic()
        except asyncio.TimeoutError:
            # Keep draining TCP during the outage. Only the idle timer may
            # close either side of the healthy relay.
            if self.blackhole:
                raise AssertionError("relay idle timer fired during blackhole")
            writer.close()
            raise AssertionError("relay hit its 100-second idle timer")
        except (asyncio.IncompleteReadError, ConnectionResetError):
            self.eof.add(direction)

    async def connect(self, client_reader, client_writer, port):
        server_reader, server_writer = await asyncio.open_connection("127.0.0.1", port)
        try:
            async with asyncio.TaskGroup() as tasks:
                tasks.create_task(self.pump(client_reader, server_writer, 0))
                tasks.create_task(self.pump(server_reader, client_writer, 1))
        finally:
            server_writer.close()
            client_writer.close()


def snapshot(path):
    try:
        return json.loads(path.read_text())
    except FileNotFoundError:
        return {}


async def probe(stack, work, name, port, *args):
    output = work / f"{name}.json"
    env = os.environ.copy()
    env["FLAGORIA_SERVER_REQUIRE_INVITE"] = "0"
    for key in ("DATA", "CONFIG", "CACHE"):
        env[f"XDG_{key}_HOME"] = str(work / name / key.lower())
    with (work / f"{name}.log").open("w") as log:
        process = await asyncio.create_subprocess_exec(
            env.get("GODOT", "godot"), "--headless", "--path", ".", "--max-fps", "30",
            "--script", "res://tests/late_join_probe.gd", "--", "--websocket", "--heartbeat",
            f"--port={port}", f"--out={output}", *args, env=env, stdout=log, stderr=log,
        )

    async def stop():
        if process.returncode is None:
            with suppress(ProcessLookupError):
                process.kill()
        await process.wait()

    stack.push_async_callback(stop)
    return process, output


async def session(work, upstream, host, suspended, idle):
    name = "suspended" if suspended else "foreground"
    relay = Relay()
    links = []

    def accept(reader, writer):
        links.append(asyncio.create_task(relay.connect(reader, writer, upstream)))

    async with AsyncExitStack() as stack:
        listener = await asyncio.start_server(accept, "127.0.0.1", 0)
        await stack.enter_async_context(listener)
        port = listener.sockets[0].getsockname()[1]
        client, output = await probe(stack, work, name, port)
        try:
            def admitted():
                peer_id = snapshot(output).get("id", "0")
                if int(peer_id) > 1 and all(
                    peer_id in snapshot(path).get("players", {}) for path in (output, host)
                ):
                    return peer_id

            peer = await until(admitted, 35, f"{name}: client never joined")
            assert len(links) == 1, f"{name}: unexpected relay reconnect"
            if idle:
                relay.quiet = True
                started = time.monotonic()

                def stayed_connected():
                    assert admitted() == peer and not relay.eof, "quiet session disconnected"
                    if links[0].done():
                        links[0].result()
                    return time.monotonic() - started >= 120

                await until(stayed_connected, 121, "quiet session observation expired")
                assert all(relay.frames[direction, op] for direction in (0, 1) for op in (9, 10)), (
                    f"expected ping and pong in both directions, observed {relay.frames}"
                )
                print(f"PASS quiet WebSocket survived 120 s with a 100 s idle timer ({relay.frames})")

            assert not relay.eof, f"{name}: relay closed before blackhole"
            if suspended:
                relay.cut_on_client_ping = True
                await until(lambda: relay.blackhole, 100, "client did not send a ping")
            else:
                relay.blackhole = True
            started = time.monotonic()
            if suspended:
                client.send_signal(signal.SIGSTOP)
                try:
                    resume_at = time.monotonic() + 26
                    await until(lambda: time.monotonic() >= resume_at, 27, "suspension expired")
                    assert 0 not in relay.eof, "client socket closed while suspended"
                finally:
                    client.send_signal(signal.SIGCONT)
                await until(lambda: snapshot(output).get("rejoin_offered"), 3,
                            "client did not offer Rejoin on resume")

            def cleared():
                server_state = snapshot(host)
                return (snapshot(output).get("rejoin_offered") and server_state.get("id") == "1"
                        and peer not in server_state["players"]
                        and int(peer) not in server_state["live_peers"])

            await until(cleared, max(0, 55 - (time.monotonic() - started)),
                        f"{name}: client and server did not clear the session within 55 s")
            elapsed = time.monotonic() - started
            assert elapsed <= 55, f"{name}: cleanup took {elapsed:.1f} s"
            if links[0].done():
                links[0].result()
            assert not snapshot(output).get("errors"), snapshot(output)
            print(f"PASS {name} WebSocket cleared after {elapsed:.1f} s")
        except Exception:
            print(f"{name} relay frames: {relay.frames}, closed sides: {relay.eof}")
            print(f"{name} client: {snapshot(output)}")
            print(f"{name} host players: {snapshot(host).get('players')}")
            raise
        finally:
            for link in links:
                link.cancel()
            await asyncio.gather(*links, return_exceptions=True)


async def main(outage_only):
    with tempfile.TemporaryDirectory(prefix="websocket-heartbeat-") as temp:
        work = Path(temp)
        with closing(socket.socket()) as port_picker:
            port_picker.bind(("127.0.0.1", 0))
            port = port_picker.getsockname()[1]
        try:
            async with AsyncExitStack() as stack:
                _, host = await probe(stack, work, "host", port, "--dedicated", "--island-homes")
                await until(lambda: snapshot(host).get("id") == "1", 35, "server never started")
                scenarios = [session(work, port, host, False, not outage_only)]
                if not outage_only:
                    scenarios.append(session(work, port, host, True, False))
                results = await asyncio.gather(*scenarios, return_exceptions=True)
                failures = [result for result in results if isinstance(result, Exception)]
                if failures:
                    raise ExceptionGroup("WebSocket heartbeat scenarios failed", failures)
        except BaseException:
            for log in sorted(work.glob("*.log")):
                print(f"--- {log.name}\n{log.read_text()[-4000:]}")
            raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--outage-only", action="store_true", help="run the foreground drop only")
    asyncio.run(main(parser.parse_args().outage_only))
