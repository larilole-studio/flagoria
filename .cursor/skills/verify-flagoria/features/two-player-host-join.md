# Two-player Host/Join

Drive: drives/two_player/two_player_host.gd
Source: flagoria_main.gd
Source: Scripts/shell/menu_join_flow.gd

Two-player Host/Join starts a listen-server on one instance and connects a second instance so both players share one map. The Self-Host screen accepts a host display name and Multiplayer accepts a username. Menu → Scores shows both names, with “(You)” on the local row.

## Sub-features

- `mp-host` Main Menu → Self-Host → Host new world creates the server (UDP port `9786`) and spawns the host player.
- `mp-join` Main Menu → Multiplayer → Join with the host address (`localhost` for the same machine) connects and receives map params from the host.
- `mp-move-attack-regen` both players move, attack, and regenerate (manual checklist).

## How to get to it (user POV)

- Instance A: Open Self-Host, press Host new world, then Continue to world. Instance B: Open Multiplayer, enter `localhost` or the host address, then press Join.
- Follow the README **Two-player play-test checklist** when present.

## Driving it with verify-flagoria helpers

Preconditions:

- Two display-capable game processes for the GUI checklist; none for the headless peer tests or the two-launch drive.

- **Automated today.** `test_dedicated_session_smoke` (`tests/net/test_dedicated_session_smoke.gd`) starts one headless dedicated server and two headless clients. Client A holds an input action (`ui_right`, `ui_left`, `ui_down`, or `ui_up`) until it has moved at least 4 px. The server and client B see A’s stopped position and the returning profile at that position under a new peer ID. `test_dedicated_server_join` is one client and map params. `test_mob_*_two_players` and `test_mobs_sync_to_peer` are headless mob sync. None of these click Main Menu Host or Join. Do not mark the GUI path of `mp-host` / `mp-join` verified from `./tools/verify.sh` alone. The Join-port drive in [Join an address with an optional port](./join-port.md) does click Join, for one client, and checks that server's seeds and nearby ground. It is not this pair and it does not prove two humans, a synced cut, or a synced sword hit. See [Dedicated server](./dedicated-server.md).
- **Drive (two launches, #283).** Launch `drives/two_player/two_player_host.gd` under xvfb, then `drives/two_player/two_player_client.gd` after the host prints `VERIFY_READY`. The host enters Grove, the client enters River, and both open Scores.
- **Proof.** Both launches exit 0. `host-scores` shows Grove (You) and River. `client-scores` shows Grove and River (You). [Saved worlds](./saved-worlds.md) covers restoring the host name through the CI save/load drive.
- **Manual.** Run two instances; complete the README checklist (host, join, move, attack, regen, death).
- **[Tracking #45](https://github.com/larilole-studio/flagoria/issues/45).** The required Netcode stress check runs `test_dedicated_session_smoke`. The two-launch drive clicks the menu buttons but is not run in CI. Two GUI humans cutting or landing a sword hit are still not proven.
- **Proof.** For manual runs: short note in `artifacts/out/e2e-summary.txt` that checklist steps passed. For #45: attach the smoke log path.

## Gotchas

- Join recognizes a returning profile at the same server address and port. The host resumes the last position it observed and the resource balance it recorded. A fresh profile starts normally. The restart proof is described in [Late-join world state](./late-join-state.md).

- Headless multiplayer tests and probes charge at most 250 ms per frame poll against failure deadlines (#182). A scheduler stall leaves time to observe the expected state when the peer connection survives. The stress runner still enforces its 60-second wall-clock limit per run.

- Transport is `ENetMultiplayerPeer` on port `9786` (UDP). Firewall/VPN must allow it for remote friends.
- Host params must sync to the client; a map mismatch means RPC/params regress.
- Never `pkill` by process name during cleanup — only recorded PIDs.
- Both launches use UDP port `9786`; two pairs at once on one machine clash, so run one pair at a time.
- The pair lives in `drives/two_player/`, not `drives/`, so `verify-drive.yml` (which runs each `drives/*.gd` alone) does not start half a pair.
- The client drive cannot use `start_game()`, which starts a world; it waits for `JoinButton` itself and prints its own `VERIFY_READY` line.
