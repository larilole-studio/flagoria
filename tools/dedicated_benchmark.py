#!/usr/bin/env python3
"""Measure a seeded dedicated session on Linux, locally or in a Docker image."""
import argparse
import asyncio
from contextlib import AsyncExitStack
import json
import math
import os
from pathlib import Path
import platform
import re
import socket
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
DOCKER = os.environ.get("DOCKER", "docker")
ERROR = re.compile(r"SCRIPT ERROR:|Parse Error|Failed to load script")
SAMPLE_PREFIX = "BENCH_SAMPLE "


def godot_env(directory, **settings):
    return dict(os.environ, XDG_DATA_HOME=str(directory / "data"),
                XDG_CONFIG_HOME=str(directory / "config"),
                XDG_CACHE_HOME=str(directory / "cache")) | settings


def launch(stack, directory, name, command, env=None):
    path = directory / f"{name}.log"
    with path.open("w") as log:
        proc = subprocess.Popen(command, cwd=ROOT, env=env, stdout=log,
                                stderr=subprocess.STDOUT)
    stack.callback(stop, proc)
    return proc, path


def stop(proc):
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()


async def wait_for(check, processes, seconds, description):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        for proc, log in processes:
            if proc.poll() is not None:
                raise RuntimeError(f"{log.stem} exited early\n{log.read_text()[-4000:]}")
        result = check()
        if result:
            return result
        await asyncio.sleep(0.05)
    tails = "\n".join(f"{log.stem}: {log.read_text()[-1200:]}" for _, log in processes)
    raise RuntimeError(f"Timed out waiting for {description}\n{tails}")


class UdpRelay(asyncio.DatagramProtocol):
    def __init__(self, server, sent):
        self.server = server
        self.sent = sent
        self.client = None

    def connection_made(self, transport):
        self.transport = transport

    def datagram_received(self, data, source):
        if source == self.server:
            if self.client is not None:
                self.sent["server_to_peer"] += len(data)
                self.transport.sendto(data, self.client)
        elif self.client is None or source == self.client:
            self.client = source
            self.sent["peer_to_server"] += len(data)
            self.transport.sendto(data, self.server)


async def relay(stack, transport, destination, sent):
    if transport == "udp":
        connection, _ = await asyncio.get_running_loop().create_datagram_endpoint(
            lambda: UdpRelay(destination, sent), local_addr=("127.0.0.1", 0))
        stack.callback(connection.close)
        return connection.get_extra_info("sockname")[1]

    async def copy(reader, writer, direction):
        while data := await reader.read(65536):
            writer.write(data)
            await writer.drain()
            sent[direction] += len(data)
        writer.write_eof()

    async def connect(reader, writer):
        remote_writer = None
        try:
            remote_reader, remote_writer = await asyncio.open_connection(*destination)
            await asyncio.gather(copy(reader, remote_writer, "peer_to_server"),
                                 copy(remote_reader, writer, "server_to_peer"))
        except OSError:
            pass  # Join or disconnect success is checked through the Godot peers.
        finally:
            writer.close()
            if remote_writer is not None:
                remote_writer.close()

    listener = await asyncio.start_server(connect, "127.0.0.1", 0)
    await stack.enter_async_context(listener)
    return listener.sockets[0].getsockname()[1]


def key_values(path):
    values = {}
    for line in path.read_text().splitlines():
        fields = line.split(maxsplit=1)
        if len(fields) == 2:
            key, value = fields
            values[key] = value
    return values


def process_sample(pid, container):
    proc = Path("/proc") / str(pid)
    status = key_values(proc / "status")
    stat = (proc / "stat").read_text().rsplit(")", 1)[1].split()
    sample = {
        "second": time.time(),
        "cpu_s": (int(stat[11]) + int(stat[12])) / os.sysconf("SC_CLK_TCK"),
        "rss_kib": int(status["VmRSS:"].split()[0]),
        "rss_peak_kib": int(status["VmHWM:"].split()[0]),
    }
    if container:
        cgroup = (proc / "cgroup").read_text().strip().removeprefix("0::/")
        path = Path("/sys/fs/cgroup") / cgroup
        usage = int((path / "memory.current").read_text())
        cache = int(key_values(path / "memory.stat")["inactive_file"])
        sample.update(container_cpu_s=int(key_values(path / "cpu.stat")["usage_usec"]) / 1e6,
                      container_working_set_kib=max(0, usage - cache) // 1024,
                      container_peak_kib=int((path / "memory.peak").read_text()) // 1024)
    return sample


def resources(samples, prefix=""):
    key = prefix + "cpu_s"
    rates = [100 * (b[key] - a[key]) / (b["second"] - a["second"])
             for a, b in zip(samples, samples[1:])]
    a, b = samples[0], samples[-1]
    return {"cpu_mean_pct": 100 * (b[key] - a[key]) / (b["second"] - a["second"]),
            "cpu_peak_pct": max(rates)}


def unused_port(transport):
    kind = socket.SOCK_DGRAM if transport == "udp" else socket.SOCK_STREAM
    with socket.socket(type=kind) as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def run_server(stack, directory, args, port):
    transport = "enet" if args.transport == "udp" else "websocket"
    if args.image:
        name = directory.name
        stack.callback(subprocess.run, [DOCKER, "rm", "-f", name],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15)
        protocol = "udp" if args.transport == "udp" else "tcp"
        proc, log = launch(stack, directory, "server", [
            DOCKER, "run", "--name", name, "-p", f"127.0.0.1:{port}:9786/{protocol}",
            "-e", "FLAGORIA_BENCHMARK=1", "-e", "FLAGORIA_SERVER_TRANSPORT=" + transport,
            "-e", "FLAGORIA_SERVER_REQUIRE_INVITE=0",
            "-v", f'{directory / "world.json"}:/benchmark/world.json:ro',
            "--tmpfs", "/data:rw,uid=10001,gid=10001", "--entrypoint", "/bin/sh",
            args.image, "-ec", "cp /benchmark/world.json /data/world.json; exec ./docker/entrypoint.sh",
        ])
        return proc, log, name
    env = godot_env(directory / "server", FLAGORIA_SERVER_TRANSPORT=transport,
                    FLAGORIA_BENCHMARK="1", FLAGORIA_SERVER_PASSWORD="", FLAGORIA_WEBSOCKET_BIND="",
                    FLAGORIA_SERVER_REQUIRE_INVITE="0")
    proc, log = launch(stack, directory, "server", [
        GODOT, "--headless", "--path", str(ROOT), "--", "--server", f"--port={port}",
        "--save-file=" + str(directory / "world.json")], env)
    return proc, log, None


def telemetry(log, start, end):
    rows = []
    for line in log.read_text().splitlines():
        if line.startswith(SAMPLE_PREFIX):
            row = json.loads(line[len(SAMPLE_PREFIX):])
            if start <= row["second"] < end:
                rows.append(row)
    return rows if len(rows) == end - start else None


def percentile(values, fraction):
    return sorted(values)[math.ceil(len(values) * fraction) - 1]


async def benchmark(args, directory):
    peer = [GODOT, "--headless", "--path", str(ROOT), "--script",
            "res://tools/dedicated_benchmark_peer.gd"]
    subprocess.run([*peer, "--", "fixture", str(directory), str(args.players)],
                   env=godot_env(directory / "fixture"), check=True, timeout=45)
    # The fixture contains synthetic profiles. Only the save is visible to the container.
    (directory / "world.json").chmod(0o644)
    async with AsyncExitStack() as stack:
        processes = []
        port = unused_port(args.transport)
        server, server_log, container = run_server(stack, directory, args, port)
        processes.append((server, server_log))
        await wait_for(lambda: "Dedicated server listening" in server_log.read_text(),
                       processes, 60, "server listener")
        pid = server.pid
        if container:
            pid = int(subprocess.check_output(
                [DOCKER, "inspect", "-f", "{{.State.Pid}}", container], timeout=10))
        counters = []
        for i in range(args.players):
            sent = {"peer_to_server": 0, "server_to_peer": 0}
            counters.append(sent)
            listen = await relay(stack, args.transport, ("127.0.0.1", port), sent)
            endpoint = ("ws://" if args.transport == "websocket" else "") + f"127.0.0.1:{listen}"
            processes.append(launch(stack, directory, f"peer{i}", [
                *peer, "--max-fps", "60", "--", "play", str(directory), str(i), endpoint],
                godot_env(directory / f"peer{i}",
                          FLAGORIA_BENCHMARK_POSE=str(int(args.transport == "websocket")))))
            await wait_for(lambda: (directory / f"ready{i}").exists(),
                           processes, 75, f"peer {i} to join")
            if i + 1 < args.players:
                # Give the shared loopback address time to replenish an admission attempt.
                await asyncio.sleep(1)
        start = math.ceil(time.time()) + 1
        schedule = directory / "schedule"
        schedule.write_text(f"{start} {args.seconds}")
        schedule.rename(directory / "start")
        await asyncio.sleep(max(0, start - time.time()))
        before = [row.copy() for row in counters]
        samples = [process_sample(pid, container)]
        end = start + args.seconds
        while time.time() < end:
            await asyncio.sleep(min(0.25, max(0, end - time.time())))
            samples.append(process_sample(pid, container))
        rates = [{key + "_bytes_s": (last[key] - first[key]) / args.seconds for key in last}
                 for first, last in zip(before, counters)]
        await wait_for(lambda: all((directory / f"result{i}").exists()
                                   for i in range(args.players)), processes, 10, "workload results")
        rows = await wait_for(lambda: telemetry(server_log, start, end), processes,
                              5, "last server telemetry sample")
        peers = [json.loads((directory / f"result{i}").read_text()) | rates[i]
                 for i in range(args.players)]
        if args.transport == "websocket":
            add_motion_metrics(peers, rows, args.seconds)
        (directory / "stop").touch()
        errors = [log.stem for _, log in processes if ERROR.search(log.read_text())]
        ticks = [tick for row in rows for tick in row["physics_ms"]]
        if (errors or not ticks or max(ticks) <= 0
                or any(row["entities"]["players"] != args.players for row in rows)
                or any(p["moved_px"] < 4 or p["swings"] == 0 for p in peers)
                or not any(p["walls_built"] for p in peers)
                or not any(p["walls_hit"] for p in peers)):
            raise RuntimeError(f"Incomplete workload or telemetry, logs with errors: {errors}, "
                               f"sample seconds: {len(rows)}, peers: {peers}")
        result = {
            "schema": 1, "transport": args.transport, "players": args.players, "seconds": args.seconds,
            "seed": 11, "image": args.image, "host_cpu_count": os.cpu_count(),
            "host": platform.machine(), "godot": args.godot_version, "commit": args.commit,
            "tick_ms": {"p50": percentile(ticks, 0.5), "p95": percentile(ticks, 0.95),
                        "max": max(ticks), "count": len(ticks)},
            "process": resources(samples) | {
                "rss_mean_kib": sum(s["rss_kib"] for s in samples) / len(samples),
                "rss_peak_kib": max(s["rss_peak_kib"] for s in samples),
            },
            "peers": peers, "samples": [{"elapsed_s": row["second"] - start,
                                         "entities": row["entities"]} for row in rows],
            "resource_samples": [dict(row, second=row["second"] - start) for row in samples],
        }
        if container:
            result["container"] = resources(samples, "container_") | {
                "working_set_peak_kib": max(s["container_working_set_kib"] for s in samples),
                "memory_peak_kib": max(s["container_peak_kib"] for s in samples),
            }
        return result


def add_motion_metrics(peers, rows, seconds):
    for peer in peers:
        peer_id = str(peer.pop("peer_id"))
        rows_for_peer = [row["motion"].get(peer_id, {}) for row in rows]
        pose_frames = sum(row.get("pose_frames", 0) for row in rows_for_peer)
        sync_frames = sum(row.get("sync_frames", 0) for row in rows_for_peer)
        byte_count = sum(row.get("bytes", 0) for row in rows_for_peer)
        observers = peer.pop("pose_ages_usec")
        ages = [age / 1000 for samples in observers.values() for age in samples]
        if byte_count == 0 or (len(peers) > 1 and (
            len(observers) != len(peers) - 1 or not ages or min(ages) < 0 or pose_frames == 0
        )):
            raise RuntimeError(f"Incomplete motion telemetry for peer {peer_id}")
        peer["motion"] = {
            "pose_frames": pose_frames,
            "sync_frames": sync_frames,
            "frames_s": (pose_frames + sync_frames) / seconds,
            "bytes": byte_count,
            "bytes_s": byte_count / seconds,
            "applied_pose_samples": len(ages),
            "applied_pose_p95_ms": percentile(ages, 0.95) if ages else None,
            "applied_pose_max_ms": max(ages) if ages else None,
        }


def metrics(run):
    result = {
        "Tick p50 (ms)": run["tick_ms"]["p50"],
        "Tick p95 (ms)": run["tick_ms"]["p95"],
        "Tick max (ms)": run["tick_ms"]["max"],
        "Process RSS mean (MiB)": run["process"]["rss_mean_kib"] / 1024,
        "Process RSS peak (MiB)": run["process"]["rss_peak_kib"] / 1024,
        "Process CPU mean (%)": run["process"]["cpu_mean_pct"],
        "Process CPU peak (%)": run["process"]["cpu_peak_pct"],
        "Join p50 (ms)": percentile([p["join_ms"] for p in run["peers"]], 0.5),
        "Peer send mean (B/s)": sum(p["peer_to_server_bytes_s"] for p in run["peers"]) / run["players"],
        "Peer receive mean (B/s)": sum(p["server_to_peer_bytes_s"] for p in run["peers"]) / run["players"],
        "Entities max": max(sum(row["entities"].values()) for row in run["samples"]),
    }
    if all("motion" in peer for peer in run["peers"]):
        motion = [peer["motion"] for peer in run["peers"]]
        result["Motion frames/s per peer (mean)"] = sum(row["frames_s"] for row in motion) / len(motion)
        result["Motion bytes/s per peer (mean)"] = sum(row["bytes_s"] for row in motion) / len(motion)
        if run["players"] > 1:
            result["Applied pose age p95 (slowest peer, ms)"] = max(
                row["applied_pose_p95_ms"] for row in motion)
            result["Applied pose age max (ms)"] = max(row["applied_pose_max_ms"] for row in motion)
    if "container" in run:
        result.update({
            "Container working set peak (MiB)": run["container"]["working_set_peak_kib"] / 1024,
            "Container memory peak (MiB)": run["container"]["memory_peak_kib"] / 1024,
            "Container CPU mean (%)": run["container"]["cpu_mean_pct"],
            "Container CPU peak (%)": run["container"]["cpu_peak_pct"],
        })
    return result


def markdown(run, previous=None):
    title = f'## {run["transport"].upper()} · {run["players"]} player(s) · {run["seconds"]} s'
    values = metrics(run)
    if previous is None:
        return "\n".join([title, "", "| Metric | Value |", "|---|---:|",
                          *(f"| {key} | {value:.2f} |" for key, value in values.items()), ""])
    fields = ("schema", "transport", "players", "seconds", "seed", "godot", "host", "host_cpu_count")
    if any(previous[key] != run[key] for key in fields) or ("container" in previous) != ("container" in run):
        raise ValueError("Compare runs with the same workload, Godot version, host shape and runtime type")
    baseline = metrics(previous)
    return "\n".join([title, "", "| Metric | Before | After | Change |", "|---|---:|---:|---:|",
                      *(f"| {key} | {baseline[key]:.2f} | {value:.2f} | {value - baseline[key]:+.2f} |"
                        for key, value in values.items() if key in baseline), ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="mode", required=True)
    run = modes.add_parser("run")
    run.add_argument("--players", type=int, choices=range(1, 9), default=1)
    run.add_argument("--transport", choices=("udp", "websocket"), default="udp")
    run.add_argument("--seconds", type=int, default=30)
    run.add_argument("--image", help="local Docker image built from this checkout (Linux cgroup v2)")
    run.add_argument("--output", type=Path, required=True, help="output JSON path")
    compare = modes.add_parser("compare")
    compare.add_argument("before", type=Path)
    compare.add_argument("after", type=Path)
    args = parser.parse_args()
    if args.mode == "compare":
        print(markdown(json.loads(args.after.read_text()), json.loads(args.before.read_text())))
        return
    if args.seconds < 6:
        parser.error("--seconds must be at least 6")
    args.commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    with tempfile.TemporaryDirectory(prefix="flagoria-bench-") as scratch:
        directory = Path(scratch)
        args.godot_version = subprocess.check_output(
            [GODOT, "--version"], env=godot_env(directory / "version"), text=True).strip()
        result = asyncio.run(benchmark(args, directory))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    summary = markdown(result)
    args.output.with_suffix(".md").write_text(summary)
    print(summary)


if __name__ == "__main__":
    main()
