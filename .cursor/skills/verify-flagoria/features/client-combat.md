# Client combat

Drive: drives/client_combat.gd
Source: Scripts/player/player.gd
Source: Scripts/player/player_combat.gd
Source: Scripts/player/player_health.gd
Source: flagoria_main.gd
Source: Scripts/mechanics/mobs/mob.gd

The combat drive selects Medium before starting the world to keep its seeded encounter within walking distance.

[#895](https://github.com/larilole-studio/flagoria/issues/895) covers combat replication in a peer fixture. The client starts an aimed sword swing. The host checks its overlap and line of sight, applies mob damage, and replicates the mob's health and hurt state. When the mob touches the client, the host applies contact damage and respawns the client at full health.

Each player keeps their own wood and stone through death and respawn. The game stores inventory locally per player. The historical player bow was removed in #771. The [ranged weapons design](../../../../docs/ranged-weapons.md) records its history. The current player ranged weapon is the [bomb](./bomb-throw.md).

Players respawn near the gate of their home castle while they own it. If they lose it, they respawn at another castle they own or at their assigned home seat if they own none. The host uses the current player ID and castle ownership, including after a reconnect or restart.

## Headless checks

- `test_client_combat_two_players` uses a fixed map and a two-peer ENet session. The client swings at 30 degrees first outside sword range and then inside it. Both copies show the same swing turn, and both see the second swing take the slime from 2 HP to 1 and enter its hurt state. Mob contact then takes the client to zero. The host and client agree on each damage step, the respawn location, and the return to full health. Each peer retains its distinct wood and stone balances.
- `test_bomb_two_players` checks accepted host and client bomb damage to the opposing player. `test_attack_angle_two_players` checks invalid aim fallback. The dedicated round drive checks a second client’s view of a mob kill. See [Combat and aiming](./combat-and-aiming.md) and [Dedicated cut-and-hit round](./dedicated-play-round.md).
- `test_dedicated_session_smoke` checks both clients’ respawns on a fresh, fixed-seed WebSocket world with two planned homes. Both clients and the server agree on the landing positions before and after a client reconnects, and after both clients rejoin a restarted server in reverse order. A captured-castle fixture checks the fallback to another owned castle and to the home seat when a player owns no castles. Allow about 20 additional seconds for the restart and capture rounds.
- `test_dedicated_websocket_pvp` joins two clients to a seeded dedicated server. A swing at the vacated position misses, then each player takes one half-heart of damage from the other in range. The server disconnects a client whose outbound queue cannot take a position update, and the other client keeps moving. Allow about 20 seconds for the three headless peers.

Run the focused stress set from the repository root. The client combat scenario takes about 15 seconds per run.

```sh
python3 tools/stress_netcode.py -n 3 --only=client_combat_two_players,bomb_two_players,attack_angle_two_players,dedicated_play_round,soldier_fight_two_players
```

## Display drives

Use `bin/launch.sh drives/client_combat.gd --display` for the host-only run. For the paired run, launch an observing host, wait for `VERIFY_READY`, then open the client on the same unused UDP port. Allow about 30 seconds for the host-only drive and 40 seconds for the paired drive under xvfb.

```sh
FLAGORIA_COMBAT_ROLE=observer FLAGORIA_COMBAT_PORT=19786 bin/launch.sh drives/client_combat.gd --display
FLAGORIA_COMBAT_ROLE=client FLAGORIA_COMBAT_PORT=19786 bin/launch.sh drives/client_combat.gd --display
```

The fighter walks to a mob, aims by dragging from the attack button, swings, and stays in contact until death. Review `sword-aim.png` for the cone toward the mob, `sword-hit.png` for the hurt mob, `zero-health.png` for the empty hearts and hidden fighter, and `respawn.png` for the fighter back at their castle with full hearts. In the paired run, compare the host and client snapshots for the same mob HP, client death and respawn. The host HUD shows the host's own hearts, so use the accompanying JSON for the host's view of client HP.
