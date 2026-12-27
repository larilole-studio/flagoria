# Walls and cities sync

Drive: drives/walls_cities.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/conquest/cities.gd

In a two-player game the host owns free-form walls and city formation (#498).
The Wall tool stays visible. A client's wall drag is a request on
`StructureRequests`. The host checks reach and the solo footprint, spends wood
with the solo rules, writes the chain and sends the free-form cells plus the
solved auto junction cells. Connecting pieces match on every peer. `Cities.tick`
runs on the host. A closed loop around a flag tower, and the loss of that loop,
are sent to every peer. A late joiner receives the same walls, auto junctions
and cities.

## Sub-features

- `wall-shown` the Wall tool stays visible while a peer is connected.
- `wall-request` the client sends `request_place` for `wall_block`. The host
  writes with `write_wall` and the client spends 3 wood per cell only after
  `receive_charge`. A water cell is refused and the client's wood stays put.
- `wall-pieces` the placed cell's palisade piece and collar caps match on the
  host, the client and a late joiner, and so do the auto junction tile names.
- `city-host` `Cities.tick` on the host adds the tower's city when the client
  closes the loop. Both peers report the same cities keys. Erasing one ring
  cell drops that key on the host, the client and a late joiner.
- `late-join` a peer that joins after the place matches the host's free-form
  walls, auto junctions and cities.

## How to get to it (user POV)

1. Host a game and join from a second peer.
2. On either peer, open Buildings. Wall is shown.
3. With wood, place a wall on clear land. Both peers see the same pieces.
   The builder's wood drops by 3 per cell. A cell on
   water does not.
4. Close a loop around a flag tower. The tint appears on both peers. Open a
   gap and that city goes away on both.

## Driving it with verify-flagoria helpers

Time cost: `test_wall_place_two_players`
about 8–15 s alone with `--only=` (three Godot peers); `test_city_change_two_players`
about 4–7 s alone (worst 6.5 s over 50 headless runs). In the Netcode stress job each is one scenario at that
job's tier (5 or 20). The drive is about 20–40 s under xvfb.

- **Run (headless).** `godot --headless --path . --script res://tests/run_tests.gd -- --only=wall_place_two_players,city_change_two_players`.
- **Proof.** `PASS test_wall_place_two_players` and `PASS test_city_change_two_players`, with no `FAIL` after them. The wall test fails unless a water request leaves the client on 4 wood, the accepted palisade connects to the castle without a collar, and the free-form pieces, caps and auto junction names match on the host, the client and a late joiner. The city test fails unless the host accepts the client's freestanding first side and its closed loop puts the same cities keys on both peers, a late joiner matches those keys and the walls, and opening one ring cell removes that tower's city on all three.
- **Drive (live).** `bin/launch.sh drives/walls_cities.gd --seed 11 --display`.
  It hosts and shows the Wall tool with a peer connected. The client waits for
  the host to observe its build position, requests a wooden tower, and closes a
  loop around it. The drive checks that both peers report a city for the tower
  placed at the requested anchor and owned by the client. It snapshots
  `wall-tool` and `host-city`. The client writes `client-city.png` in the same
  evidence directory.

## Gotchas

- Inventories stay local. The host charges the placer with `receive_charge` after it accepts. It does not spend the host's wood for a client's wall.
- A client must not call `place_wall_cells`. The host uses `write_wall`, then `apply_wall_state`.
- Auto junction cells are `StructurePlacer` auto cells. The snapshot sends each solved tile name so a late joiner matches the host even when the chunk is drawn later.
- `Cities.tick` on a client does not rebuild and does not clear the host's list.

The city row compares the owning peer and the exact wall and interior cells before and after the host opens the ring. These are the inputs for team trim and territory tint. The [construction passage scenario](./build-sync.md) also checks the replay of a client-built gate and a host sword break.

World-wall commands apply on the host. A client uses the replica snapshot for
wall state. `test_building_seam_connecting` checks the command boundary, and
`test_multiplayer_world_save_restart` checks rebinding and replication after a
restart with buildings, walls, and soldiers.
