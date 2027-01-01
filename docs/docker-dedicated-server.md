# Dedicated server in Docker

A non-root image runs the current Godot 4.7.2 Linux editor with `--headless -- --server`. It is not an export preset. The bare `godot -- --server` path in [Laptop dedicated server](laptop-dedicated-server.md) stays as it is.

From the repository root, on a machine that already has Docker:

```bash
FLAGORIA_BUILD_COMMIT="$(git rev-parse --short=8 HEAD)" docker compose up -d --build
docker compose logs -f
```

The log shows `Dedicated server listening on UDP port 9786`. Compose publishes that UDP port on the machine. It does not change a firewall, a VPN, or UPnP, and it does not use host networking. Do not forward the port onto a public address. Another computer on the same LAN joins the machine's LAN IPv4 at port `9786`. Two clients moving on that LAN is a manual check. Friends off that LAN use [Private VPN access](private-server.md). Publishing `9786:9786` on every host interface is not that step.

Loopback only:

```bash
FLAGORIA_PUBLISH=127.0.0.1:9786:9786 docker compose up
```

Another UDP port, inside the container and on the host:

```bash
FLAGORIA_SERVER_PORT=9799 FLAGORIA_PUBLISH=9799:9799 docker compose up
```

Join `that-ipv4:9799`.

For a server built from a release tag, set `FLAGORIA_BUILD_VERSION` to that tag
before starting Compose. The version must match the clients' build version.
Local source builds use `dev` by default.

For a public server, start Compose with `FLAGORIA_SERVER_REQUIRE_INVITE=0`.
The setting applies to both transports. See [Admission mode](dedicated-server.md#admission-mode)
for seat reservations, address throttling and first-admin setup.

To restrict joins, set `FLAGORIA_SERVER_PASSWORD` in the Compose environment
before starting the service. This setting also applies with the WebSocket
override. See [Optional join password](dedicated-server.md#optional-join-password).

Compose mounts a named `saves` volume at `/data`. `FLAGORIA_SAVE_FILE` defaults
to `/data/world.json`. Keep the file under `/data` so `docker compose down`
followed by `docker compose up -d` resumes the same world. Keep the volume when
bringing Compose down. Removing it with `docker compose down --volumes` deletes
the saved world.

The image creates `/data` for the non-root server (UID `10001`). If you replace
the named volume with a bind mount, give UID `10001` write access to the host
save directory and any existing save files.

`FLAGORIA_PARAMS_FILE` is a separate read-only bind mount. Its generation
parameters seed the world when the save file is absent. Copy the map save as
bytes because current saves use gzip.

```bash
FLAGORIA_PARAMS_FILE=./island.json docker compose up -d
```

Compose runs `params-preflight` once before starting the dedicated service.
It reads the mounted map save even when a world save already exists. On
success it reports the seed and the number of starting home islands (1–8).
If startup fails, run `docker compose logs params-preflight` for the
`Dedicated params preflight failed:` diagnostic, correct the mount, and
rerun `docker compose up`. Preflight has no access to the saves volume.

`docker compose stop` sends SIGTERM. The process saves the world, closes its multiplayer listener, prints one `Dedicated server stopped.` line, and exits 0. A joined client returns to the main menu. Docker restarts the server after it exits unless an operator explicitly stopped it (`restart: unless-stopped`). `FLAGORIA_CRASH_ONCE=1` is only for the smoke: the process exits 1 once, then the restart policy starts it. Leave it unset.

The image imports the project during the build. Its home directory is writable and is discarded with the container. The process is not root.

`tools/docker_dedicated_smoke.sh` builds the image. One client is a second container on the compose network (menu after SIGTERM, params seed, one-shot crash restart). Separately, host processes dial `127.0.0.1` on the published UDP port: two of them on 9786 see each other move, then rejoin within 60 seconds of `docker compose restart`, and one on 9799 checks the mounted seed. From the main menu, open Join Server and enter `localhost` to join a host on the same machine. A blank Join field shows `Enter the host's IP address` before any connection attempt. `player_joined` is printed before `create_client`, so that line alone is not a connection. The smoke prints host name resolution and, on failure, the server log and the client log. Two machines on a physical LAN were not run.

## Resource limits and VM checks

The base and WebSocket configurations cap the server at 1.5 CPU cores,
512 MiB of RAM with no additional swap, and 128 tasks. Docker drops all
Linux capabilities and sets `no-new-privileges`. The local logging driver
rotates three files at 10 MiB each.

The limits cover a seeded benchmark at 1, 4 and 8 players across UDP and
WebSocket. The highest 250 ms container CPU reading was 1.006 cores. Adding
25% and rounding up to the next quarter-core gives 1.5 cores. The higher
memory reading was the process RSS high-water mark of 222.78 MiB. Doubling
it and rounding up to the next 128 MiB gives 512 MiB.

Validate the limits on a 2-vCPU VM with at least 2 GiB of RAM using a
representative populated save. After the server is listening, run
`docker stats` during joins and record the highest dedicated-container
memory reading. Measure from starting Join to the player's world appearing.
Record the median and slowest of five joins per transport, with the VM
tier, map size, save revision, and player count. Use the actual tunnel URL
for the WebSocket sample. Check `docker compose ps` and the server log for
restarts or memory-limit failures between attempts.

## WebSocket mode

Use Docker Compose 2.24.4 or newer to apply the WebSocket overlay:

```bash
docker compose -f docker-compose.yml -f docker-compose.websocket.yml up -d
```

This selects `FLAGORIA_SERVER_TRANSPORT=websocket` and replaces the UDP
port mapping with TCP on `127.0.0.1:9786`. A connector running on the
host can reach that loopback address without publishing a game port on an
external host interface. For a different port, set both
`FLAGORIA_SERVER_PORT=9799` and `FLAGORIA_PUBLISH=127.0.0.1:9799:9799`
before running the same command. Follow the
[HTTP tunnel setup](dedicated-server.md#play-through-an-http-tunnel) to
publish the WebSocket URL.

## Automatic release updates

On a Linux host with systemd, Git, Python 3.8+ and Docker Compose 2.24.4 or newer,
use a dedicated clone of the public Flagoria repository at `/opt/flagoria`.
Start the WebSocket stack from a clean, detached checkout at its currently
deployed published release tag. Use `v1.4.0-test.51` or later so the updater
can verify the server's reported version after a rollback. Keep the existing
Compose project name and settings so updates and rollbacks reuse the same save
volume. Put any
project settings, including a custom loopback port, in the checkout's
`.env` file so manual and scheduled starts use the same settings. The
system service runs as root by default and expects a root-owned clone. For
a clone owned by another deployment account, add a `[Service]` drop-in
with `User=` set to that account and give it Docker access.

From a checkout containing the updater, install it outside the deployment
clone so switching tags leaves the updater in place:

```bash
sudo install -D -m 0644 deploy/flagoria-update.py /usr/local/lib/flagoria/flagoria-update.py
sudo install -m 0644 deploy/release-join-probe.gd /usr/local/lib/flagoria/
sudo install -m 0644 deploy/flagoria-updater.{service,timer} /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now flagoria-updater.timer
```

By default, the `test` channel follows published prereleases and stable
releases. To follow only stable releases or change the 30-minute minimum
between deployment attempts, set these values in
`/etc/default/flagoria-updater`:

```ini
FLAGORIA_UPDATE_CHANNEL=stable
FLAGORIA_UPDATE_MIN_INTERVAL_SECONDS=1800
```

The timer polls every five minutes using unauthenticated outbound GitHub
requests. It keeps the loopback WebSocket binding and requires no webhook
or GitHub token. The updater sets `FLAGORIA_BUILD_VERSION` to the release tag
for every rebuild, overriding any value in `.env`. Before replacing the live
container, it checks the rendered Compose build version and uses a separate
Compose project to join a disposable server from the rebuilt image over
WebSocket. The client must enter the world and see the selected build version.
The probe uses a fresh save and admission settings for an isolated test world.
The live container must then offer the expected build version over the local
WebSocket. If a check fails, the updater rebuilds the previous release with
its own tag and repeats the checks. View the deployed tag and time in
`/var/lib/flagoria-updater/deployment.json`, and see deployment and
rollback messages with `journalctl -u flagoria-updater.service`. On its
first run the updater records the existing tag and starts the cooldown.

After building the dedicated image, a local development checkout can run the
disposable join check with `FLAGORIA_BUILD_VERSION=dev python3
deploy/flagoria-update.py --preflight dev --allow-dev`.

## Benchmark a disposable server

Build an image from the same commit as the headless clients. On a Linux Docker
host with cgroup v2, import the checkout once with the project's Godot version,
then run the full matrix twice during a quiet period. The runner starts a fresh
container and save for every case. The published ports and traffic counters are
on loopback.

```bash
docker build -t flagoria-dedicated-bench .
for run in a b; do
  for transport in udp websocket; do
    for players in 1 4 8; do
      python3 tools/dedicated_benchmark.py run --image flagoria-dedicated-bench \
        --transport "$transport" --players "$players" --seconds 30 \
        --output "artifacts/out/benchmark/$run/$transport-$players.json"
    done
  done
done
python3 tools/dedicated_benchmark.py compare \
  artifacts/out/benchmark/a/udp-8.json artifacts/out/benchmark/b/udp-8.json
```

Omit `--image` for a native Linux run. The report includes join time from dial
to local player spawn, scene tick time (p50, p95 and max),
server process RSS and its high-water mark, CPU consumption as a percentage of
one core, relayed bytes per direction per peer, and the entity
mix once per second. It counts players, mobs, traders, soldiers, placed
structures and free wall cells. Tick time spans the physics-frame signal
through the end of scene physics callbacks. Engine physics and idle/network
processing are reflected in the process CPU counters. Each peer runs a timed sequence of movement,
wall placement and sword swings on a seeded save. The workload checks for
movement, a replicated build and a replicated hit. The synthetic profiles start
with wood so resource gathering stays outside the timed sequence.

Docker rows use the container's cgroup CPU counters and memory working set
(`memory.current - inactive_file`, the Docker CLI convention on cgroup v2).
The raw `memory.peak` includes file cache and starts at container boot. The
runner reads the cgroup of Docker's server PID, so run it on the Docker host
with access to that process and its cgroup. The CI artifact covers one player
for six seconds on each transport. Use the longer matrix for sizing.

Two 12-second runs of each player/transport combination on the same 8-vCPU
Linux host established the following comparison bands. Values are absolute
differences between matching runs unless shown as a percentage.

| Metric | Observed maximum difference | Comparison band |
|---|---:|---:|
| Tick p50 / p95 | 0.11 / 0.21 ms | 0.15 / 0.25 ms |
| Slowest tick | 2.13 ms | 2.5 ms |
| Peak process RSS, container working set or cgroup memory | 1.7 MiB | 2 MiB |
| Mean CPU (one core = 100%) | 2 percentage points | 3 percentage points |
| Peak CPU over sampling intervals | 12 percentage points | 15 percentage points |
| Median join time | 286 ms | 300 ms |
| Mean relayed bytes per peer, either direction | 6% | 7% |
| Maximum entity count | 2 | 3 |

The bands describe this host and workload. Use them as a reference when
comparing matched runs, and build a fresh baseline when hardware, image,
transport or workload changes. The single slowest tick and join latency were
more variable than the steady-state metrics.

### WebSocket motion cadence

The continuous position synchronizers for mobs, soldiers and spit projectiles
use a 50 ms replication interval. WebSocket player poses have their own 50 ms
interval. Spawn state and reliable on-change events use their existing paths.
The actual snapshot frame rate depends on when the multiplayer loop polls and
how many updates fit in a frame.

For a motion comparison, run the four- and eight-player WebSocket workload
with 40 ms of one-way packet delay and 1% packet loss in each direction. Apply
the impairment below TCP so retransmissions and ordered delivery affect the
observed positions. Count continuous snapshot frames and their payload bytes
per receiving peer, separately from the benchmark's total relayed bytes.
Measure transform age from the sender's snapshot timestamp to the observer's
application timestamp. For the maximum age of a held position, include the
time until the observer replaces that position with its next snapshot.
