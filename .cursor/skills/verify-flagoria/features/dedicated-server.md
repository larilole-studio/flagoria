# Dedicated server

Drive: not player-facing
Source: Scripts/net/player_invites.gd
Source: Scripts/net/dedicated_server.gd
Source: Scripts/mechanics/combat/bomb_throws.gd
Source: Scripts/mechanics/conquest/cities.gd

`-- --server [--port N] [--params <file>] [--save-file=<path>]` boots a headless host with no local player that clients join through the normal Join path.

## Sub-features

- `ds-port` port parsing (`test_server_port_from_args`).
- `ds-join` a client joins a headless server and gets the map params and its own player.
- `ds-client-presentation` a dedicated host skips chart ticks, parchment updates, bomb redraws and city redraws, while bomb phases, city rebuilds and saved exploration stay on the host (`test_dedicated_client_presentation`). Two clients still chart, show bombs and keep city simulation; after a server restart the returning client restores the saved chart (`test_dedicated_presentation_peers`).
- `ds-params` `--params <file>` hosts the map in that save (#193); a joining client gets exactly its params, and a missing file stops the server with exit 1 before it listens. A byte copy of a current gzip save loads the same way, and version 1 and 2 files still load (`test_params_mount_copy`). Without a configured save path, `--params` restores the full world.
- `ds-persistence` `--save-file=<path>` restores the world before considering `--params`. A joining client sees the saved wall even with a leftover temp file. A corrupt save stops startup (`test_dedicated_server_save_path`). The server autosaves there every 60 seconds and saves again on SIGTERM.
- `ds-world-restart` `test_dedicated_world_restart` starts with an empty save location, has a client cut trees and place a wall, observes the autosave, then checks the cuts and wall from a new server process after SIGTERM.
- `ds-two-move` `test_dedicated_session_smoke`: one dedicated server and two headless clients. Client A holds an input action until it moves at least 4 px. The server and client B see that position and the returning profile under a new peer ID.
- `ds-session-handoff` `test_dedicated_session_smoke`: two headless clients join a seeded dedicated server. One sends movement input, leaves, and returns with the same profile. The server and observer see the moved player under its new peer ID.
- `ds-home-capacity` the WebSocket round of `test_dedicated_session_smoke` fills two seats with distinct profiles and checks the refusal shown to a third identity. `test_dedicated_home_capacity_wide` joins eight profiles over UDP and checks that every seat has an active owner. The [stress routing guide](../ci-netcode-stress.md) names the gates and timing reports.
- `ds-seat-release` `test_dedicated_session_smoke`: on each transport, an observer sees an abandoned starter castle return to the unclaimed pool after the reconnect grace period. A guest takes that seat and releases it on disconnect, then the original profile returns at its previous position. Allow about 25 s extra across both transports.
- `ds-websocket` the same smoke runs over TCP. It verifies movement and rejoin and checks that a wall built by one client is visible on the server and its observer. Allow an extra ~10 s for the WebSocket round. See [Join Server](./join-port.md) for the player drive.
- `ds-invites` `test_dedicated_invite_flow` exercises both UDP and WebSocket. The first verified player can issue an invite, a new name requires a valid code, and redemption preserves progress across a device change. A bound device can retry with its redeemed code while a newly issued code remains available to a replacement device.
- `ds-verified-name` the same smoke checkpoints the world and starts a fresh server process. On UDP and WebSocket, a different device key claiming the same name with different capitalization fails authentication. The original key rejoins and restores its saved position. Allow roughly 5 s per transport for the restart and two joins.
- `ds-session-log` the smoke checks ordered connection, admission and disconnect events for every peer before restart on UDP and WebSocket, including the fresh rejoin ID. The WebSocket refusal and the password fixture check a fixed rejection reason followed by disconnect. All lifecycle lines must match the allowed fields. Each log check prints its elapsed time and uses the existing processes.
- `ds-websocket-pvp` `test_dedicated_websocket_pvp` checks sword range against current positions and verifies that a saturated WebSocket peer is disconnected while another peer keeps moving. See [Client combat](./client-combat.md).
- `ds-quit` SIGTERM closes the multiplayer listener, prints `Dedicated server stopped.` once, and exits 0 (`test_server_quit`). A client that joined with `add_player_joined` is back on the main menu within 6 s of SIGTERM.
- `ds-docker` the same process in a non-root image (`docs/docker-dedicated-server.md`). A one-shot Compose dependency checks the read-only params mount before server startup. `test_params_mount_copy` checks the CLI's literal seed and starting-player count for current and legacy saves. Docker smoke checks malformed, truncated and wrong-shape mounts, then reports the valid preflight's runtime. Docker restarts the server after a crash unless an operator stops it. Not a player drive.
- `ds-release-preflight` the Docker smoke workflow joins disposable WebSocket servers with candidate, rollback, and opt-in dev tags. Each client enters the world and sees the matching build version. CI records elapsed time for these checks.
- `ds-vpn` private VPN access is a manual runbook (`docs/private-server.md`). It is not a player drive and not a CI gate.

## How to get to it (user POV)

- `godot --headless --path . -- --server --port 9799`, then Main Menu → Multiplayer → Join `127.0.0.1:9799` (see [Join an address with an optional port](./join-port.md); details in `docs/dedicated-server.md`).

## Driving it with verify-flagoria helpers

- **Proof.** Each header `-- test_server_port_from_args`, `-- test_dedicated_server_join`, `-- test_server_params_from_args`, `-- test_dedicated_server_params_file`, `-- test_params_mount_copy`, `-- test_server_quit`, `-- test_dedicated_client_presentation`, `-- test_dedicated_session_smoke` appears in the log, no `FAIL` line follows it, and the run ends with `All tests passed.` and `Verification passed.` `test_dedicated_session_smoke` is the CI move proof. [Join an address with an optional port](./join-port.md) clicks Join for one client and checks server seeds and rendered ground. [Dedicated cut-and-hit round](./dedicated-play-round.md) checks actions across two clients. Time cost: `server_quit` ~4–8 s in verify, and about that for each netcode-stress run. `params_mount_copy` adds four short headless processes. `dedicated_client_presentation` adds about 1 s in verify. `dedicated_presentation_peers` is a nightly process scenario, about 20 s.

## Gotchas

- The join test picks a free UDP port and kills only the server it started.
- Dedicated boot passes `with_castle` false, so it places no starting castle. That is intentional.
- Chunk refresh follows `World/<local unique id>`. The dedicated server is peer 1 with no player node, so it does not follow joiners.
- Cities do nothing while a peer is connected. Tower capture and flags-held points run on the host and replicate ([Conquest sync](./conquest-sync.md), #497).

`test_dedicated_server_params_file` also verifies restored wall health and the returning profile’s resource balance after booting from a mounted save.

## WebSocket heartbeat proof

- `ds-websocket-heartbeat` runs in **Netcode stress**. The loopback relay checks the admitted client and server sockets' 25 s native heartbeat, then uses fixture-only 1 s client and 2 s server intervals. The quiet rows exchange ping/pong in both directions. The relay then drops all frames without forwarding TCP closure. Both endpoints clear the session after their missed pong deadlines, and the suspended client closes on its first eligible poll. Run `python3 tools/websocket_heartbeat_probe.py` after importing the project on Linux. Allow about 10 s.

## Required WebSocket admission

`test_dedicated_websocket_held_upgrade` uses the same seeded played world and loopback relay as nightly. A client admitted with its initial map held sees one visible timeout and disconnects without entering. The next join stays out while the relay holds its upgrade response, then stays out after admission until the map service resumes and the client sees the four walls. The probes check the socket state on sends and fail on peer errors, including errors from attempted sends to unopened or closed sockets. The stress summary times the scenario separately.

Run `python3 tools/stress_netcode.py -j 1 -n 1 --only=dedicated_websocket_held_upgrade`. The focused `test_websocket_join_version_mismatch` still checks the menu message with both versions in regular verify.

## Nightly proxied WebSocket joins

`test_dedicated_websocket_proxy_join` runs clients through a loopback HTTP/1.1 WebSocket upgrade proxy with delayed headers and seeded jitter on relayed bytes. A player moves and builds four walls before a fresh profile joins. Both the fresh profile and the returning builder must enter the match and see the walls. The builder also restores its home and position under a new peer ID.

Run `python3 tools/stress_netcode.py -j 1 -n 1 --only=dedicated_websocket_proxy_join`. Failure logs identify the stage and include each peer's last snapshot.

## WebSocket motion budgets

The required Netcode stress job times the short motion row separately from its session smoke. Seed 11 places one player and three continuous transform synchronizers in a loopback WebSocket session. Over 90 physics ticks at 45 Hz it allows up to 41 pose frames and 41 full-sync frames per observer at the approved 20 Hz cadence. The source has a 2,800-byte ceiling and each observer has a 4,500-byte ceiling. The pose encodes its simulation tick in the fixture position. One observer polls every tick and the other polls every six ticks. Their applied poses must stay within 7 and 11 ticks respectively. A faster sender exercises rejection by both the pose-frame cap and the byte cap. Allow about 5 seconds for both cases after import.

The dedicated benchmark runs WebSocket at four and eight players. Its JSON reports per-peer motion frames and bytes, rates and applied remote hero pose age. The motion class includes relayed pose RPCs and full synchronizer frames. It excludes join, control and on-change delta frames. Byte totals include WebSocket framing and remove the benchmark-only pose timestamp. The age starts at the sender timestamp and ends when the observer applies the pose. Use these loopback runs to collect baseline measurements. The impaired-network comparison and tuning target belong to #1382.
