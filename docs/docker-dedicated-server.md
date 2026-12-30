# Dedicated server in Docker

A non-root image runs the current Godot 4.7.2 Linux editor with `--headless -- --server`. It is not an export preset. The bare `godot -- --server` path in [Laptop dedicated server](laptop-dedicated-server.md) stays as it is.

From the repository root, on a machine that already has Docker:

```bash
docker compose up -d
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
