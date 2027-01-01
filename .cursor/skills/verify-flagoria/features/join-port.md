# Join an address with an optional port

Drive: drives/join_port.gd
Source: Scripts/net/join_address.gd
Source: Scripts/net/join_dial.gd
Source: Scripts/net/join_handshake.gd
Source: Scripts/net/map_join_sync.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/ui/number_pad.gd

Join Server trims surrounding whitespace and trailing slashes on host-only inputs. A bare domain such as `play.example.test` tries secure WebSocket on port 443, then UDP on port 9786. IP addresses, single-label hosts such as `localhost`, addresses with an explicit port, and addresses prefixed with `udp://` use UDP. An explicit `ws://` or `wss://` URL uses WebSocket, and pasted `http://` and `https://` URLs map to `ws://` and `wss://`. URL paths and queries are kept.

## Sub-features

- `join-port-default` `127.0.0.1` and `localhost` use UDP port `9786`.
- `join-port-explicit` `host:port` connects over UDP on that port. The field keeps the entered address.
- `join-port-reject` a missing host, a non-numeric port, a port outside 1–65535, or more than one colon shows a menu error before dialing.
- `join-websocket` accepts a WebSocket URL with an optional port and path. The letter keyboard includes `/`. The displayed drive proves URL entry and joining. The dedicated session smoke proves replication.
- `join-admission` Join waits for the player's initial world state. The menu shows both versions on a version mismatch and gives a reason if all starting islands are reserved, the server requires a verified device identity, or the world fails to arrive.
- `join-domain` a bare domain tries secure WebSocket first. When both attempts fail, the failure screen names WebSocket and UDP. The saved row after success uses the transport that connected.

The `test_websocket_join_version_mismatch` test checks the menu message and the server log (about 4 s). The dedicated session smoke checks a fresh profile's refusal after the two starting islands have been reserved, then checks that the original profile can still return (under 2 s additional).

## How to get to it (user POV)

- Select Multiplayer, enter `localhost` and press Join to connect to a host on the same machine on UDP `9786`.
- Or type `127.0.0.1:9799` (the letter keyboard already has `:`) and press Join to reach a dedicated server that was started with `--port 9799`.
- Enter `ws://127.0.0.1:9800` for a local WebSocket server or the bare domain of a securely tunneled server.
- A bad address stays on Join Server with the error under the field. The typed text is kept.

## Driving it with verify-flagoria helpers

Time cost: `join_port_button` ~7 s in verify (one ~6 s no-listener wait); `join_port_dedicated` ~5 s in verify and ~5 s × 8 on the full netcode-stress tier (4 at a time). The live drive adds up to 12 s for the unreachable domain.

- **Run (headless).** `godot --headless --path . --script res://tests/run_tests.gd -- --only=join_port_button,join_port_dedicated`, or full `tools/verify.sh`. Both tests press the Join button.
- **Drive (live).** `bin/launch.sh drives/join_port.gd --display` (## launch: --seed 42). The drive starts dedicated servers on loopback `9786` and `9799`, enters `localhost` and clicks Join, returns to the menu, opens Join Server, types `host:abc` and `127.0.0.1:9799`, and clicks Join each time. It then uses the keyboard slash key to enter `ws://127.0.0.1:9800` and joins the TCP listener. Snapshots: `default-address`, `joined-default`, `invalid-address`, `unreachable-domain`, `joined-9799`, `masked-password`, `wrong-password`, `joined-websocket`. The [failed-join drive](./join-fail.md) captures the timeout screen.
- **Headless bare-domain fixture.** After project import, run `tools/verify_join_domain.sh` (Linux with passwordless sudo), or run `FLAGORIA_VERIFY_JOIN_DOMAIN=1 tools/verify.sh`. CI runs it automatically. The fixture presses Join with a bare domain in a private loopback namespace. It checks admission and the saved endpoint for WSS and UDP fallback, then checks the failure message with neither listener available. The `PASS join_domain` line records elapsed time. Allow about 15 s in verify, including the final UDP timeout.
- **Proof.** Headers `-- test_join_port_button` and `-- test_join_port_dedicated` with no `FAIL` after them. The drive log has `join_port: ready port=9786 host=localhost field='localhost' players=<peer> seeds=978601,978602,978603,978604,978605 local_altitude=42 ground=81/81` and `join_port: ready port=9799 host=127.0.0.1 field='127.0.0.1:9799' players=<peer> seeds=979901,979902,979903,979904,979905 local_altitude=978601 ground=81/81`, plus `join_port: invalid`. Each of the three joins shows a player under `World`. The WebSocket join also shows the server map for TCP 9800. Each of the 81 nearby cells must have a tile on the ground layer or the sky-island sea layer.

## Gotchas

- IPv6 is not accepted. `::1` is an unsupported address, not host `:` and port `1`.
- Each transport gets up to 6 s. The UDP client keeps dialing for 6 s (`set_timeout(8, 800, 3000)` on each attempt, a fresh attempt every 1 s), so the port-1 case fails in about 6 s.
- The drive uses UDP `9786` and `9799` and TCP `9800`. Run one copy at a time to avoid port conflicts.
- This drive clicks Join for one client and checks server seeds and nearby ground. It does not prove two humans, a synced cut, or a synced sword hit.
