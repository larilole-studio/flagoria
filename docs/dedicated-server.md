# Dedicated server

Time-boxed findings for a headless dedicated server, plus the dedicated-server boot path that followed the spike (`-- --server`, see [Dedicated server boot](#dedicated-server-boot)).

**Current state.** The project targets Godot 4.7 (feature tags `4.7`, `Mobile`). The spike checks below were re-run on Godot 4.7.2 with the same results unless a section says otherwise. Since the spike, `-- --server` boots a headless host with no local player, and `test_dedicated_server_join` in `tests/run_tests.gd` proves that a client can join it. `export_presets.cfg` now exists but has only the Android preset. There is still no dedicated-server export preset.

## Go / no-go

**Conditional go** on the engine. **No-go** on shipping a dedicated server from product code alone.

Godot 4.7.2 can run headless, bind ENet on UDP, and accept peers. Multiplayer clients connect to this dedicated process from the **Multiplayer** menu. The project still uses the editor binary for the server because it has no dedicated export preset.

## Environment

- Engine: Godot 4.7.2 stable (`$GODOT --version` reports `4.7.2.stable.official…`)
- Project feature tags include `4.7` and `Mobile`
- Product networking: `ENetMultiplayerPeer`, port `9786` in `flagoria_main.gd`

Run commands from the repo root with `GODOT` set to the 4.7.x editor binary.

## 1. Headless project launch

After import (`./tools/verify.sh` or `$GODOT --headless --path . --editor --quit`), start the project headless:

```bash
timeout 15 "$GODOT" --headless --path .
```

Result: exit `124`. The project does not quit on its own, so `timeout` stops it after 15 seconds and reports 124. Output is the engine banner only. The main scene loads (main menu). No window or GPU (`--headless` uses the headless display driver and dummy audio).

Without `-- --server`, a headless launch opens the main menu without binding a server port.

Without a prior import, the first headless open can fail to load `flagoria_main.tscn` until resources are imported. That matches the CI import step.

## 2. Dedicated Server export vs editor `--headless --path`

### Engine support

- `$GODOT --help` documents `--headless` and the export flags.
- The 4.7.2 binary includes dedicated-server export support (`dedicated_server` preset option, editor string "Export as dedicated server").

### This repo and host

- `export_presets.cfg` has one preset, `Android` (`dedicated_server=false`). There is no Linux or dedicated-server preset.
- Godot 4.7.2 export templates are installed on the verification host.

Attempt:

```bash
"$GODOT" --headless --path . --export-release "Dedicated Server" "$TMPDIR/flagoria_ds"
```

Result:

```text
ERROR: Invalid export preset name: Dedicated Server.
The following presets were detected in this project's `export_presets.cfg`:
```

Conclusion: for server spikes, `$GODOT --headless --path .` (editor binary plus project) is enough and matches CI. A Linux Dedicated Server export needs a Linux preset with `dedicated_server=true`. None is committed yet.

## 3. Startup options (`OS.get_cmdline_user_args()`)

Godot forwards arguments after `--` to user code:

```bash
"$GODOT" --headless --script <throwaway_script> -- --server --port=9786
```

Observed from a throwaway script (not in the repo):

```text
USER_ARGS=["--server", "--port=9786"]
```

`flagoria_main.gd` reads these arguments for the dedicated-server boot below.

## 4. ENet UDP 9786 under headless (throwaway)

A minimal throwaway project outside the game repo showed:

| Step | Result |
| --- | --- |
| `ENetMultiplayerPeer.create_server(9786)` headless | `CREATE_SERVER_ERR=0`, `SERVER_BOUND port=9786` |
| OS listen check | UDP `*:9786` owned by the Godot process |
| Second process `create_client("127.0.0.1", 9786)` | `CREATE_CLIENT_ERR=0`, client sees `PEERS=[1]`, `CLIENT_DONE connected=true` |

Headless ENet listen and peer connect work on 4.7.2 without a GPU. Re-run on a free port when 9786 is already taken by another local server.

The headless `test_dedicated_session_smoke` starts a dedicated server and two clients. Client A walks using an input action. The server and client B see A within 1 px of its stopped position. A leaves and rejoins with the same profile, and all peers see A at that position under a new peer ID. The [Join-port drive](../.cursor/skills/verify-flagoria/features/join-port.md) checks that the Join button connects and loads the map. The [dedicated cut-and-hit round](../.cursor/skills/verify-flagoria/features/dedicated-play-round.md) checks two clients cutting and fighting.

## Dedicated server boot

After import, start a dedicated server from the repo root:

```bash
"$GODOT" --headless --path . -- --server
"$GODOT" --headless --path . -- --server --port 9799
```

`--port N` and `--port=N` are accepted. The default is UDP `9786`. `--params <file>` (or `--params=<file>`) hosts the map in a map save (`MapSave`, `.json`; `user://`, `res://` or an absolute path):

```bash
"$GODOT" --headless --path . -- --server --params /srv/flagoria/island.json
```

Without either input file, the server uses the current `MapGen.params`. On success the log shows:

```text
Dedicated server listening on UDP port 9786
```

What the boot does (`start_dedicated_server` in `flagoria_main.gd`):

- Hides the main menu and spawns no local player (no node `1` under `World`).
- Prepares the selected world or generation inputs. Seeds left at 0 are randomized.
- Generates the origin chunk. `with_castle` is false, so this boot does not place a starting castle. That is intentional: a dedicated host has no local player.
- Joining clients get a player and the full map params through the existing Join path (`receive_map_params`).

A port outside 1 to 65535, a port that cannot be bound, or an invalid file selected for startup logs an error and exits `1`. A launch without `--server` behaves as before.

On maps with planned player homes, a signed profile reserves its seat for 300
seconds after leaving. Set `FLAGORIA_SEAT_RESERVATION_SECONDS` to an integer
from 0 to 86400 to change the grace period. A value of 0 releases the seat
on disconnect. Guests without a profile release their seat immediately.
When the reservation expires, the starter castle becomes available to the
next player. The signed profile retains character progress and property
outside the starter castle and can return when a seat is available.

The dedicated listener allows up to 12 remote peers and up to four concurrent
game authentication exchanges. Authentication starts have a burst allowance
of six and replenish at three per second. ENet applies the 12-peer ceiling
at the listener. WebSocket applies the ceiling to multiplayer authentication
and admission after the HTTP upgrade. Godot's WebSocket handshake timeout is
three seconds. Set a separate limit on pending TCP and HTTP connections at the
HTTP tunnel or its upstream proxy.

The server runs until it is stopped. `kill -TERM <pid>` closes ENet, prints one line `Dedicated server stopped.`, and exits 0. A joined client returns to the main menu. A laptop LAN runbook is [Laptop dedicated server](laptop-dedicated-server.md): default UDP `9786`, optional `--port`, and the machine's LAN IPv4. That LAN join is manual, not a CI gate. Friends off that LAN use [Private VPN access](private-server.md). The process still has no bind flag; the VPN address and the host firewall are a manual step.

For a persistent world, set `--save-file=<path>` to an absolute path or a
`user://` file.

```sh
"$GODOT" --headless --path . -- --server --params /srv/flagoria/island.json --save-file=/srv/flagoria/world.json
```

If the save exists, the server restores the world edits, clock, and player
progress from it. A save that cannot be read stops startup with exit `1`.
If the save is absent, `--params` supplies the generation parameters, or the
server uses the defaults when it has no params file. The server writes the
world to the configured path every 60 seconds during play and again on
SIGTERM. An interrupted write leaves the previous save intact.

A launch without `--save-file` can still load a full world from `--params`.
`--save-as=world-name` still writes to `user://saves/world-name.json` on SIGTERM
when no explicit save path is configured.

For fresh generation, a seed can set the optional `params.ruin_site_count` field
from 0 to 24. Zero and omitted values use the map-size defaults. A positive
count requests roughly one abandoned citadel for every two early ruins.
The host may place fewer if the seed lacks dry, accessible sites with enough
room between the ruins and starter homes. Check the first checkpoint for the
actual count in `world.ruined_sites.sites` before using a seed on a live server.

The seed-42 example generates eight starter homes on separate land components,
14 early ruins, and seven abandoned citadels on a 2,049 × 2,049 tile map. Use the
gzip file with `--params` and a new `--save-file` to generate that world.
[Seed-42 params](https://github.com/larilole-studio/flagoria/raw/42e6c1106406d36140a400af6ccc803e067f7cc1/ruins-1448/seed-42.json)
· [Measured map overview](https://github.com/larilole-studio/flagoria/blob/42e6c1106406d36140a400af6ccc803e067f7cc1/ruins-1448/ruins-overview.png)

Current limits of this boot, not open bugs to fix in this note:

- The server has no local player and places no castle for it.
- Chunk refresh on a peer follows `World/<that peer's unique id>` (`TileMap._process`). The dedicated server is peer 1 and has no player node, so it does not move its chunk center after someone joins.
- Cities do nothing while `Interaction.multiplayer_on` is true. Tower capture and flags-held points run on the host and replicate to peers (#497). A client does not advance either.

Clients select Multiplayer in the main menu to open Join Server. Enter `localhost` to join a server on the same machine on UDP `9786`. A blank address shows `Enter the host's IP address` and keeps Join Server open. A hostname or an IPv4 address may include `:port` (`127.0.0.1:9799`, `localhost:9799`); a bare host keeps port `9786`. The typed text stays in the address field and in `Could not join …`. A missing host, a non-numeric port, or a port outside 1 to 65535 is rejected on the menu before any connection attempt. An address with more than one colon (such as `::1`) is rejected instead of being read as a host and a port.

`drives/join_port.gd` clicks that Join button. After entering `localhost` it waits until `world_params` are the dedicated server's seeds (not the client's local map fixture) and 81 of 81 nearby layer-0 cells are drawn (`ground=81/81`). It then returns to the menu and does the same for `127.0.0.1:9799` against a server on 9799. The dedicated cut-and-hit round covers action sync across two clients.

`test_dedicated_server_join` in `tests/net/test_dedicated_server.gd` starts a `-- --server` process, joins it through the main scene's Join path, and checks that the client gets map params and its own player and that the host has no node `1`. Waits are bounded at 30 seconds, and the server process is killed at the end. `test_dedicated_server_params_file` starts one with `--params` on a byte copy of the save and checks that the joining client gets exactly the saved params, and that a missing file exits `1`. `test_params_mount_copy` checks that byte copy, and that version 1 and 2 files still load, without starting a server.

### Optional join password

Set `FLAGORIA_SERVER_PASSWORD` in the server process environment to require a
shared password over UDP or WebSocket. Use a long, randomly generated password
and share it privately with players. An unset or empty value skips the password
check. In Join Server, enter the address and the shared password. A wrong or
missing password returns the player to Join Server before they take a seat.

The password gate requires an updated client and uses a fresh challenge for each
join attempt.

## 5. CPU and memory (rough)

Single samples on the verification host (not a full bench):

| Process | RSS (approx) | CPU (approx, short sample) |
| --- | --- | --- |
| Throwaway headless ENet server (idle) | ~104 MiB | ~29% during startup |
| Flagoria `$GODOT --headless --path .` (idle main menu) | ~123 MiB | ~15% during startup |

Idle dedicated hosting should be close to headless editor plus project. Two real GUI clients were not sampled here. Headless movement of two joiners is `test_dedicated_session_smoke`, not this spike.

## 6. Docker

[Docker dedicated server](docker-dedicated-server.md) is the container path: the official Godot 4.7.2 Linux editor, `--headless -- --server`, UDP `9786`, a read-only generation-params mount, and automatic restarts unless an operator stops the container. The Compose volume at `/data` keeps world changes when a container is recreated. The bare `godot -- --server` command in [Laptop dedicated server](laptop-dedicated-server.md) is still the path without Docker. `tools/docker_dedicated_smoke.sh` is the loopback build, join, params, and SIGTERM check.

## Admission mode

Dedicated servers require an invite for each new username by default. On an empty world,
join locally with a username before exposing the listener or tunnel. That verified identity
becomes the first admin. Open Menu → Players to create an invite for each new username.
Returning devices enter their username without a code. To move progress to a new device,
have the player leave and re-issue an invite for the same username.

For a public dedicated server, set `FLAGORIA_SERVER_REQUIRE_INVITE=0` in the
server environment. Players can use Join Server with their device identity and
leave the invite field empty. Returning players keep their existing seats under
the usual reservation rules. If every starting island is occupied or reserved,
the join screen tells the player to try again later. Username bindings and the
optional password still apply. The first verified player on an empty open world
becomes admin, so claim admin before exposing the listener or tunnel.

An open server allows three immediate join attempts per remote IP address over
UDP or WebSocket, then replenishes one attempt per second. Players behind the
same NAT share that budget. A WebSocket reverse proxy means that clients share
the proxy's budget as seen by the game server.

Set `FLAGORIA_SERVER_REQUIRE_INVITE=1` or leave the setting unset to require
invites on a dedicated server. Listen hosts allow open joins by default and can
set `FLAGORIA_SERVER_REQUIRE_INVITE=1` to require invites. Keep a configured save
path to retain dedicated username bindings and invites across restarts.

## Play through an HTTP tunnel

The dedicated server uses ENet/UDP by default. To run a WebSocket origin on
loopback, start it with:

```bash
FLAGORIA_SERVER_TRANSPORT=websocket FLAGORIA_WEBSOCKET_BIND=127.0.0.1 \
  godot --headless --path . -- --server --port 9786
```

The startup log reports `Dedicated server listening on WebSocket port 9786`.
Use `ws://127.0.0.1:9786` in Join Server for a local check.

For a public server, run a tunnel connector on the same host. For example,
in [Cloudflare Tunnel](https://developers.cloudflare.com/tunnel/get-started/),
publish the hostname `play.example.com` with service type HTTP and origin
`http://127.0.0.1:9786`. The tunnel must forward the WebSocket upgrade to
Godot. Leave the game port closed to inbound traffic on the host. Players
enter `wss://play.example.com` in Join Server. The tunnel handles
public TLS and forwards plain WebSocket traffic to the loopback origin.
Use a hostname that accepts the game client's upgrade without an
interactive browser sign-in.

The server selects one transport at startup. For a container, use the
[WebSocket Compose overlay](docker-dedicated-server.md#websocket-mode).
WebSocket traffic runs over TCP, so packet loss can delay later game
updates behind retransmissions.

## 7. Engine upgrade blockers

None found for headless ENet on 4.7.2. `--headless`, `ENetMultiplayerPeer`, and cmdline user args behave as needed.

Blockers are product and process, not engine version:

1. No dedicated-server export preset for a slim dedicated binary.
2. No GUI proof of two humans moving, cutting, or landing a sword hit on a headless host. The headless smoke is `test_dedicated_session_smoke`.


## Verification

- Run `./tools/verify.sh`. It must print `All tests passed.` and `Verification passed.`, including `PASS test_dedicated_session_smoke`.
- When `.cursor/skills/verify-flagoria/` is present, `./.cursor/skills/verify-flagoria/bin/check-map.sh` must exit 0. This feature file is `Drive: not player-facing`.

## Suggested next steps

1. Prove two GUI clients moving and fighting on a `-- --server` host. The headless input smoke does not do that.
2. SIGTERM quit is in place (`kill -TERM`, one `Dedicated server stopped.` line, exit 0). Join already accepts `host:port`.
3. Add a Linux dedicated-server export preset; document UDP `9786`.

## Acceptance vs this doc

| Criterion | Status |
| --- | --- |
| Commands and logs for headless and ENet | Documented above |
| Headless process boots as a server without a local player | Yes (`-- --server`, automated test) |
| Headless process accepts a game client that gets map params | Yes (automated test, one client) |
| Headless process accepts two headless clients; one walks with an input action and the server and the other client see that position | Yes (`test_dedicated_session_smoke`). |
| Multiplayer opens the Join screen and Join accepts an optional port | The menu navigation drive checks the route. The Join-port drive connects on `9786` and `9799` and checks the server's seeds and rendered ground. |
