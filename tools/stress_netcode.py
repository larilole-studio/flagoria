#!/usr/bin/env python3
"""Run real-process multiplayer scenarios headless and print a table.

A multiplayer scenario is a `_test_*` function in tests/run_tests.gd or a
tests/**/test_*.gd file that opens an ENet peer or starts another Godot
process, directly or through a helper (tests/helpers/test_helpers.gd, or any
other function in those files). Each run is `run_tests.gd -- --only=<name>` in a fresh Godot
process with its own XDG dirs. Runs go JOBS at a time (default 4); each
parallel slot gets its own block of UDP ports through FLAGORIA_TEST_PORTS, so
two runs never pick the same port. A run passes when it exits 0, prints
"All tests passed." and logs no script error. The run and every process it
started are killed afterwards. Godot's OS.create_process calls setsid, so
those peers are not in the run's process group; killing only the group
leaves them holding the run's stdout pipe.

The first failing run stops the shard. Remaining runs of that scenario are not started, in-flight runs are killed,
and later scenarios are not started. The table covers the runs that finished.
Each run is killed after --timeout seconds (default 60) so one hang cannot
hold the job. The slowest passing run on the measured main matrix was 36 s.

Usage:
  python3 tools/stress_netcode.py                  # N=20
  python3 tools/stress_netcode.py -n 3 --only=mob_chase_two_players
  python3 tools/stress_netcode.py -j 1             # one run at a time
  python3 tools/stress_netcode.py --list
  STRESS_SHARD_INDEX=0 STRESS_SHARD_COUNT=3 python3 tools/stress_netcode.py  # shard 0 of 3
  python3 tools/stress_netcode.py --shard-index 1 --shard-count 3
  python3 tools/stress_netcode.py --self-test
  GODOT=/path/to/godot python3 tools/stress_netcode.py

Exit 1 if a run fails. Failure logs go to artifacts/out/stress/.
"""
from __future__ import annotations

import argparse
import os
import queue
import re
import signal
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TESTS = ROOT / "tests"
RUNNER = TESTS / "run_tests.gd"
LOG_DIR = ROOT / "artifacts" / "out" / "stress"
NET_MARKERS = ("ENetMultiplayerPeer", "OS.create_process(")
# Restart coverage starts its own peers and runs once in regular CI.
VERIFY_ONLY_SCENARIOS = {
    "_test_device_profile_restart",
    "_test_dedicated_client_presentation",
}
# These scenarios share a host fixture with dedicated CLI checks that
# belong in regular verify.
NIGHTLY_FIXTURE_SCENARIOS = (
    "_test_mob_contact_two_players",
    "_test_mobs_sync_to_peer",
    "_test_points_discovery_two_players",
)
ERROR_RE = re.compile(r"SCRIPT ERROR:|Parse [Ee]rror|Failed to load script|Failed loading resource")
FUNC_RE = re.compile(r"^func (\w+)\(", re.M)
# Split into one block per parallel slot. Below 32768, the start of the Linux
# ephemeral range, so a client socket the kernel binds can't land in a block.
PORT_LO, PORT_HI = 20000, 32767
def test_sources() -> list[str]:
    """The runner, then every tests/**/test_*.gd file, in the runner's order
    (sorted by path). The shared helpers file matches the pattern too."""
    paths = sorted(set(TESTS.rglob("test_*.gd")) | {RUNNER},
                   key=lambda p: p.relative_to(TESTS).as_posix())
    return [p.read_text() for p in paths]


def net_scenarios(sources: list[str], markers=NET_MARKERS) -> list[str]:
    """Test names (without the leading underscore), in run order."""
    bodies: dict[str, str] = {}
    for source in sources:
        starts = list(FUNC_RE.finditer(source))
        for i, m in enumerate(starts):
            end = starts[i + 1].start() if i + 1 < len(starts) else len(source)
            # A runner forwarder and the helper it calls share a name.
            bodies[m.group(1)] = bodies.get(m.group(1), "") + source[m.end():end]
    net = {name for name, body in bodies.items()
           if name.removeprefix("_") in REQUIRED_SESSION_SCENARIOS
           or name in NIGHTLY_FIXTURE_SCENARIOS
           or any(k in body for k in markers)}
    changed = True
    while changed:  # a function that calls a net helper is net too
        changed = False
        for name, body in bodies.items():
            if name not in net and any(re.search(r"\b%s\(" % h, body) for h in net):
                net.add(name)
                changed = True
    return [n[1:] for n in bodies
            if n.startswith("_test_") and n in net and n not in VERIFY_ONLY_SCENARIOS]


REQUIRED_SESSION_SCENARIOS = {
    "test_dedicated_session_smoke",
    "test_dedicated_websocket_session_smoke",
    "test_dedicated_home_respawns",
    "test_dedicated_manual_rejoin",
    "test_websocket_map_join_budget",
    "test_dedicated_websocket_held_upgrade",
}
NIGHTLY_ONCE = frozenset({"test_late_join_state", "test_dedicated_home_capacity_wide"})


def nightly_scenarios(sources: list[str]) -> list[str]:
    return [name for name in net_scenarios(sources, ("OS.create_process(",))
            if name not in REQUIRED_SESSION_SCENARIOS]


# Worst-run seconds from one full main matrix (20 runs, 4 at a time).
# Scheduling only: a stale weight still runs every scenario once. A name that
# is not listed uses DEFAULT_WORST_S. Refresh when a scenario's time moves a lot.
DEFAULT_WORST_S = 8.0
SCENARIO_WORST_S = {
    "test_attack_angle_two_players": 5.3,
    "test_build_costs_buy": 7.0,
    "test_build_picker_buttons": 6.9,
    "test_barracks_build_two_players": 12.0,
    "test_soldier_train_two_players": 15.0,
    "test_soldier_move_two_players": 12.0,
    "test_soldier_formation_two_players": 8.0,
    "test_soldier_fight_two_players": 18.0,
    "test_soldier_player_two_players": 18.0,
    "test_build_sync_two_players": 8.0,
    "test_castle_build_two_players": 8.3,
    "test_castle_siege_two_players": 12.0,
    "test_castle_owners_two_players": 13.6,
    "test_castle_sync_join": 6.1,
    "test_cities_client_keeps_list": 4.2,
    "test_city_change_two_players": 14.5,
    "test_cut_refused_two_players": 10.5,
    "test_cut_save_late_join": 5.7,
    "test_cut_sync_two_players": 14.8,
    "test_dead_cut_client": 7.6,
    "test_dedicated_server_join": 9.1,
    "test_dedicated_server_params_file": 6.6,
    "test_flags_held_off_in_multiplayer": 4.2,
    "test_ingame_menu_leave": 8.8,
    "test_interact_in_multiplayer": 3.9,
    "test_join_fail_host_quits": 12.0,
    "test_join_port_dedicated": 5.9,
    "test_land_score_client_skips": 4.1,
    "test_land_score_two_players": 13.5,
    "test_legacy_save_stays_in_the_list": 3.9,
    "test_mob_chase_two_players": 6.1,
    "test_mob_contact_two_players": 8.9,
    "test_mob_spawn_rate": 5.4,
    "test_mob_sword_two_players": 8.5,
    "test_mobs_sync_to_peer": 10.8,
    "test_player_health_join_while_dead": 3.7,
    "test_player_health_sync": 4.0,
    "test_player_respawn_hold_releases": 11.7,
    "test_player_respawn_no_snapback": 5.4,
    "test_points_discovery_two_players": 7.9,
    "test_points_kill_late_join": 11.5,
    "test_points_mob_kill_once": 4.0,
    "test_points_scoreboard_four_players": 3.9,
    "test_points_scoreboard_late_join": 6.5,
    "test_points_scoreboard_two_players": 3.6,
    "test_points_sync": 4.0,
    "test_quit_prompt_on_back": 6.7,
    "test_raid_off_two_players": 6.2,
    "test_raid_two_players": 6.7,
    "test_regrow_sync_two_players": 14.4,
    "test_rejoin_sees_every_death": 10.7,
    "test_run_two_players": 7.4,
    "test_saved_world_round_trip": 4.2,
    "test_server_quit": 6.3,
    "test_spawn_late_join": 36.1,
    "test_sprout_sync_two_players": 9.9,
    "test_start_castle": 5.6,
    "test_structure_place_refused": 7.1,
    "test_structure_sync_join": 7.7,
    "test_tower_capture_off_in_multiplayer": 4.1,
    "test_tower_capture_two_players": 15.0,
    "test_tower_gun_two_players": 12.0,
    "test_tower_place_two_players": 9.1,
    "test_wall_place_two_players": 14.9,
    "test_world_save_preview": 4.3,
}


def scenario_weight(name: str) -> float:
    return SCENARIO_WORST_S.get(name, DEFAULT_WORST_S)


def shard_scenarios(names: list[str], shard_index: int, shard_count: int) -> list[str]:
    """Deterministic split. Heaviest weight first, onto the lightest shard.

    Ties go to the lower shard index. Names inside a shard are sorted.
    Every name is on exactly one shard.
    """
    if shard_count < 1:
        return []
    loads = [0.0] * shard_count
    buckets: list[list[str]] = [[] for _ in range(shard_count)]
    ordered = sorted(names, key=lambda name: (-scenario_weight(name), name))
    for name in ordered:
        slot = min(range(shard_count), key=lambda i: (loads[i], i))
        buckets[slot].append(name)
        loads[slot] += scenario_weight(name)
    return sorted(buckets[shard_index])


def port_block(slot: int, jobs: int) -> str:
    """The "LO-HI" UDP port range of one parallel slot."""
    size = (PORT_HI - PORT_LO + 1) // jobs
    lo = PORT_LO + slot * size
    return "%d-%d" % (lo, lo + size - 1)


# One hung run must not sit for minutes. The slowest passing run on the
# measured main matrix was 36 s; 60 s is the per-run budget above that.
DEFAULT_TIMEOUT = 60.0


def _descendants(pid: int) -> list[int]:
    """Child processes of pid, including ones that called setsid.

    ppid stays the parent until the parent exits, so this must run while pid
    is still alive. /proc/<pid>/stat's comm can contain spaces; ppid is the
    field after the closing parenthesis.
    """
    children: dict[int, list[int]] = {}
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            with open("/proc/%s/stat" % entry, "r", encoding="utf-8") as handle:
                stat = handle.read()
        except OSError:
            continue
        mark = stat.rfind(")")
        if mark < 0:
            continue
        fields = stat[mark + 2:].split()
        if len(fields) < 2:
            continue
        try:
            parent = int(fields[1])
            child = int(entry)
        except ValueError:
            continue
        children.setdefault(parent, []).append(child)
    found: list[int] = []
    stack = [pid]
    while stack:
        current = stack.pop()
        for child in children.get(current, []):
            found.append(child)
            stack.append(child)
    return found


def _kill_pids(pids) -> None:
    for pid in pids:
        try:
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass


def _stop_process(proc: subprocess.Popen, tracked: set[int]) -> str:
    """Kill proc, the setsid children it spawned, and return any unread output.

    communicate() waits for EOF on the stdout pipe. A child Godot started
    with OS.create_process inherits that pipe and calls setsid, so killing
    the process group does not close it. Read with a bound so a survivor
    cannot hold the stress job.
    """
    if proc.poll() is None:
        tracked.update(_descendants(proc.pid))
    _kill_pids(tracked)
    try:
        os.killpg(proc.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    try:
        drained, _ = proc.communicate(timeout=2)
    except subprocess.TimeoutExpired:
        return ""
    return drained or ""


def run_command(cmd: list[str], timeout: float, stop: threading.Event,
                env: dict | None = None) -> tuple[str, float, str]:
    """Run cmd. Returns (kind, seconds, output). kind is pass, fail, timeout, or abort.

    pass/fail are the process's own result. timeout means it was killed at
    `timeout`. abort means `stop` was set and the process was killed.
    """
    start = time.monotonic()
    proc = subprocess.Popen(cmd, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, start_new_session=True)
    out = ""
    reason = ""
    tracked: set[int] = set()
    try:
        while True:
            if proc.poll() is None:
                tracked.update(_descendants(proc.pid))
            try:
                out, _ = proc.communicate(timeout=0.2)
                break
            except subprocess.TimeoutExpired:
                # The leader already exited and a setsid child still holds
                # the pipe. Reap that child and read the leader's result.
                if proc.poll() is not None:
                    _kill_pids(tracked)
                    try:
                        out, _ = proc.communicate(timeout=2)
                    except subprocess.TimeoutExpired:
                        out = ""
                    break
                if stop.is_set():
                    reason = "abort"
                    break
                if time.monotonic() - start >= timeout:
                    reason = "timeout"
                    break
        if reason:
            body = _stop_process(proc, tracked)
            elapsed = time.monotonic() - start
            if reason == "abort":
                return "abort", elapsed, "ABORTED\n" + body
            return "timeout", elapsed, "TIMEOUT after %.0f s\n%s" % (timeout, body)
    finally:
        if proc.poll() is None:
            _stop_process(proc, tracked)
    elapsed = time.monotonic() - start
    ok = (proc.returncode == 0 and "All tests passed." in (out or "")
          and not ERROR_RE.search(out or ""))
    return ("pass" if ok else "fail"), elapsed, out or ""


def run_once(godot: str, name: str, timeout: float, ports: str,
             stop: threading.Event) -> tuple[str, float, str]:
    with tempfile.TemporaryDirectory(prefix="stress-") as tmp:
        env = dict(os.environ, FLAGORIA_TEST_PORTS=ports)
        for var in ("XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME"):
            env[var] = os.path.join(tmp, var.lower())
        cmd = [godot, "--headless", "--path", str(ROOT), "--script",
               "res://tests/run_tests.gd", "--", "--only=" + name]
        return run_command(cmd, timeout, stop, env)


def run_plan(names: list[str], runs: int, jobs: int, timeout: float, invoke,
             announce, on_bad=None, once: frozenset[str] = frozenset()) -> tuple[list, str]:
    """Run scenarios in order, `jobs` at a time.

    invoke(name, index, timeout, ports, stop) -> (kind, elapsed, output).
    Stops at the first failure. A row is (name, passed, finished, planned, worst).
    """
    stop = threading.Event()
    failure = [""]
    fail_lock = threading.Lock()
    slots: queue.Queue[int] = queue.Queue()
    for slot in range(jobs):
        slots.put(slot)

    def claim(msg: str) -> bool:
        with fail_lock:
            if failure[0]:
                return False
            failure[0] = msg
            stop.set()
            return True

    def one_run(name: str, i: int) -> tuple[str, float]:
        if stop.is_set():
            return "skip", 0.0
        slot = slots.get()
        try:
            if stop.is_set():
                return "skip", 0.0
            ports = port_block(slot, jobs)
            kind, elapsed, out = invoke(name, i, timeout, ports, stop)
            if kind == "abort":
                return "skip", elapsed
            if kind == "pass":
                return "pass", elapsed
            if on_bad:
                on_bad(name, i, out)
            verb = "timed out after" if kind == "timeout" else "failed in"
            msg = "FAIL %s run %d %s %.1f s; stopping the stress job" % (name, i + 1, verb, elapsed)
            if claim(msg):
                announce(msg)
            return "fail", elapsed
        finally:
            slots.put(slot)

    rows = []
    with ThreadPoolExecutor(max_workers=jobs) as pool:
        for name in names:
            if stop.is_set():
                break
            planned = 1 if name in once else runs
            futures = [pool.submit(one_run, name, i) for i in range(planned)]
            results = [f.result() for f in futures]
            finished = [r for r in results if r[0] != "skip"]
            if not finished:
                break
            passed = sum(1 for r in finished if r[0] == "pass")
            worst = max(r[1] for r in finished)
            rows.append((name, passed, len(finished), planned, worst))
            note = " (stopped)" if len(finished) < planned else ""
            announce("  %s: %d/%d, worst %.1f s%s" % (name, passed, len(finished), worst, note))
            if stop.is_set():
                break
    return rows, failure[0]


def format_table(rows: list) -> list[str]:
    table = ["| Scenario | Pass | Rate | Worst (s) |", "|---|---:|---:|---:|"]
    for name, passed, finished, planned, worst in rows:
        label = name + (" (stopped)" if finished < planned else "")
        table.append("| %s | %d/%d | %.0f%% | %.1f |" % (
            label, passed, finished, 100.0 * passed / finished, worst))
    return table


def self_test() -> int:
    """Fail-fast scheduling and the per-run timeout. No Godot."""
    fail = 0

    def check(cond: bool, detail: str) -> None:
        nonlocal fail
        if not cond:
            fail += 1
            print("FAIL " + detail, file=sys.stderr)

    calls: list[tuple[str, int]] = []

    def invoke(name, index, _timeout, _ports, stop):
        calls.append((name, index))
        if name == "b" and index == 0:
            return "fail", 1.5, "bad"
        if name == "b" and index == 1:
            while not stop.is_set():
                time.sleep(0.01)
            return "abort", 0.2, ""
        if name == "c":
            return "fail", 9.0, "should not run"
        return "pass", 0.05, "All tests passed."

    rows, msg = run_plan(["a", "b", "c"], 4, 2, 5, invoke, lambda _line: None)
    check(msg.startswith("FAIL b run 1 failed in 1.5 s;"), "fail-fast message: %r" % msg)
    check(all(name != "c" for name, _i in calls), "later scenario ran: %s" % calls)
    check(not any(name == "b" and index > 1 for name, index in calls),
          "later runs of the failed scenario started: %s" % calls)
    check(len(rows) == 2 and rows[1][0] == "b" and rows[1][1] < rows[1][2],
          "table did not record the failed scenario: %s" % rows)

    calls.clear()
    run_plan(["a"], 3, 1, 5, invoke, lambda _line: None, once=frozenset({"a"}))
    check(calls == [("a", 0)], "single-run case repeated: %s" % calls)

    kind, elapsed, out = run_command(["sleep", "30"], 0.4, threading.Event())
    check(kind == "timeout" and elapsed < 2 and out.startswith("TIMEOUT"),
          "per-run timeout: %s %.2f %r" % (kind, elapsed, out[:40]))

    stop = threading.Event()

    def trip() -> None:
        time.sleep(0.25)
        stop.set()

    threading.Thread(target=trip, daemon=True).start()
    kind, elapsed, out = run_command(["sleep", "30"], 10, stop)
    check(kind == "abort" and elapsed < 2 and out.startswith("ABORTED"),
          "abort on stop: %s %.2f" % (kind, elapsed))

    # Godot OS.create_process calls setsid and inherits stdout. A child that
    # outlives the leader must not keep communicate() blocked, and a timeout
    # must kill it even though it left the process group.
    def setsid_script(parent_sleep: float, pid_path: str) -> str:
        return (
            "import os,sys,time\n"
            "pid=os.fork()\n"
            "if pid==0:\n"
            " os.setsid()\n"
            " open(%r,'w').write(str(os.getpid()))\n"
            " sys.stdout.write('child\\n'); sys.stdout.flush()\n"
            " time.sleep(60)\n"
            " os._exit(0)\n"
            "sys.stdout.write('All tests passed.\\n'); sys.stdout.flush()\n"
            "time.sleep(%s)\n" % (pid_path, parent_sleep)
        )

    def child_alive(pid_path: str) -> bool:
        try:
            child = int(open(pid_path, encoding="utf-8").read().strip())
        except (OSError, ValueError):
            return False
        try:
            os.kill(child, 0)
        except ProcessLookupError:
            return False
        return True

    fd, pid_path = tempfile.mkstemp()
    os.close(fd)
    kind, elapsed, out = run_command(
        [sys.executable, "-c", setsid_script(0.6, pid_path)], 10, threading.Event())
    check(kind == "pass" and elapsed < 4 and not child_alive(pid_path),
          "setsid child after leader exit: %s %.2f alive=%s" % (kind, elapsed, child_alive(pid_path)))
    os.remove(pid_path)

    fd, pid_path = tempfile.mkstemp()
    os.close(fd)
    kind, elapsed, out = run_command(
        [sys.executable, "-c", setsid_script(60, pid_path)], 0.5, threading.Event())
    check(kind == "timeout" and elapsed < 3 and not child_alive(pid_path),
          "setsid child on timeout: %s %.2f alive=%s %r" % (kind, elapsed, child_alive(pid_path), out[:40]))
    os.remove(pid_path)

    universe = ["a", "b", "c", "d", "e", "f"]
    for count in (1, 2, 3, 4):
        pieces: list[str] = []
        for idx in range(count):
            pieces.extend(shard_scenarios(universe, idx, count))
        check(sorted(pieces) == sorted(universe) and len(pieces) == len(universe),
              "shard partition count=%d: %s" % (count, pieces))

    profile_probe = ["func _test_device_profile_restart():\n\tOS.create_process("]
    check(not net_scenarios(profile_probe), "device profile row should run in regular CI")
    presentation_probe = [
        "func _test_dedicated_client_presentation():\n\tvar peer := ENetMultiplayerPeer.new()"
    ]
    check(
        not net_scenarios(presentation_probe),
        "dedicated client presentation row should run in regular CI",
    )
    real = nightly_scenarios(test_sources())
    check(REQUIRED_SESSION_SCENARIOS.isdisjoint(real), "required session check included in nightly scenarios")
    for scenario in NIGHTLY_FIXTURE_SCENARIOS:
        check(scenario[1:] in real, "%s missing from nightly" % scenario[1:])
    check("test_late_join_state" in real and "test_multiplayer_world_save_restart" in real,
          "late join and restart scenarios missing from nightly")
    seen: list[str] = []
    loads: list[float] = []
    for idx in range(3):
        part = shard_scenarios(real, idx, 3)
        seen.extend(part)
        loads.append(sum(scenario_weight(name) for name in part))
    check(sorted(seen) == sorted(real) and len(seen) == len(real),
          "real scenarios are not partitioned: %d vs %d" % (len(seen), len(real)))
    check(bool(loads) and max(loads) <= min(loads) * 1.25,
          "shard weights unbalanced: %s" % loads)

    print("stress_netcode self-test: %s" % ("ok" if fail == 0 else "%d failed" % fail))
    return 1 if fail else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("-n", "--runs", type=int, default=int(os.environ.get("STRESS_RUNS", 20)))
    ap.add_argument("--only", default="", help="comma-separated scenario names")
    ap.add_argument("--timeout", type=float, default=float(os.environ.get("STRESS_TIMEOUT", DEFAULT_TIMEOUT)),
                    help="seconds per run before it is killed (default %s)" % DEFAULT_TIMEOUT)
    ap.add_argument("-j", "--jobs", type=int, default=int(os.environ.get("STRESS_JOBS", 4)),
                    help="runs at a time")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    ap.add_argument("--shard-index", type=int,
                    default=int(os.environ["STRESS_SHARD_INDEX"])
                    if os.environ.get("STRESS_SHARD_INDEX", "").isdigit() else None,
                    help="0-based shard index (with --shard-count)")
    ap.add_argument("--shard-count", type=int,
                    default=int(os.environ["STRESS_SHARD_COUNT"])
                    if os.environ.get("STRESS_SHARD_COUNT", "").isdigit() else None,
                    help="number of shards (sorted list, i %% count)")
    args = ap.parse_args()
    if args.self_test:
        return self_test()

    sources = test_sources()
    names = nightly_scenarios(sources) if not args.only else net_scenarios(sources)
    if args.only:
        wanted = ["test_" + w.strip().removeprefix("test_") for w in args.only.split(",") if w.strip()]
        unknown = [w for w in wanted if w not in names]
        if unknown:
            print("Not a multiplayer scenario: %s. Known: %s" % (", ".join(unknown), ", ".join(names)),
                  file=sys.stderr)
            return 1
        names = [n for n in names if n in wanted]
    shard_index = args.shard_index
    shard_count = args.shard_count
    if (shard_index is None) != (shard_count is None):
        print("Pass both --shard-index and --shard-count (or neither)", file=sys.stderr)
        return 1
    if shard_count is not None:
        if shard_count < 1 or shard_index < 0 or shard_index >= shard_count:
            print("shard: need 0 <= index < count and count >= 1", file=sys.stderr)
            return 1
        all_names = names
        names = shard_scenarios(all_names, shard_index, shard_count)
        print("Shard %d/%d: %d of %d scenarios" % (shard_index + 1, shard_count, len(names), len(all_names)),
              flush=True)
        print("Scenarios on this shard:\n" + "\n".join(names), flush=True)
    if args.list:
        print("\n".join(names))
        return 0
    if args.runs < 1 or args.jobs < 1:
        print("-n and -j must be at least 1", file=sys.stderr)
        return 1

    godot = os.environ.get("GODOT", "godot")
    version = subprocess.run([godot, "--version"], capture_output=True, text=True).stdout.strip()
    print("Godot %s, up to %d runs for %d scenarios, %d at a time, %.0f s per run"
          % (version, args.runs, len(names), args.jobs, args.timeout), flush=True)
    with tempfile.TemporaryDirectory(prefix="stress-import-") as tmp:
        env = dict(os.environ, XDG_CONFIG_HOME=tmp + "/c", XDG_DATA_HOME=tmp + "/d", XDG_CACHE_HOME=tmp + "/k")
        subprocess.run([godot, "--headless", "--path", str(ROOT), "--import"], env=env,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=600)

    def announce(line: str) -> None:
        print(line, flush=True)

    def on_bad(name: str, index: int, out: str) -> None:
        LOG_DIR.mkdir(parents=True, exist_ok=True)
        (LOG_DIR / ("%s_run%02d.log" % (name, index + 1))).write_text(out)

    def invoke(name: str, index: int, timeout: float, ports: str, stop: threading.Event):
        return run_once(godot, name, timeout, ports, stop)

    once = frozenset() if args.only else NIGHTLY_ONCE
    rows, failure = run_plan(names, args.runs, args.jobs, args.timeout, invoke, announce, on_bad, once)
    started = {row[0] for row in rows}
    skipped = [name for name in names if name not in started]
    if skipped:
        announce("Not started (%d): %s" % (len(skipped), ", ".join(skipped)))
    table = format_table(rows)
    print("\n".join(table))
    if failure and os.environ.get("GITHUB_ACTIONS"):
        print("::error::%s" % failure, flush=True)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a") as fh:
            note = ""
            if failure:
                note += failure + "\n\n"

            fh.write("### Netcode stress, up to %d runs each, %d at a time\n\n%s%s\n"
                     % (args.runs, args.jobs, note, "\n".join(table)))
    return int(bool(failure))


if __name__ == "__main__":
    sys.exit(main())
