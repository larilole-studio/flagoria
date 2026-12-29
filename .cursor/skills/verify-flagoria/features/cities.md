# Cities

Drive: drives/cities.gd
Source: Scripts/mechanics/conquest/cities.gd

A closed wall loop around a flag tower makes a city (#277). `Cities`
(`Scripts/mechanics/conquest/cities.gd`, the `World/Cities` node) flood-fills
from each placement's team flag through non-barrier cells. Barriers are
free-form walls and structure `WALL_*` / `PALISADE_*` cells (gates included).
Water and map edges do **not** close a city (design decision for #277): reaching
either means the region is open. A closed region with a flag tower becomes a
city owned by the tower's owner. Capturing the tower (#274) transfers the
city. Breaking the loop dissolves it. Boundary tint is drawn on the city
walls in the world; the parchment map paints the same walls in the owner's colour.
In multiplayer the host runs `Cities.tick` and sends the list (#498). A client
does not rebuild. Tower ring cells (`TOWER_STONE_*`) are not barriers — a free-form or
stone/palisade ring must enclose them. Castles use `WALL_*`, so
their enclosed plots are cities. A closed [freestanding perimeter](./freestanding-walls.md) adds the surrounding courtyard to the owned castle’s city.

## Sub-features

- `cities-closed-loop` a free-form wall ring around a wooden tower makes a
  city owned by the tower's owner; the ring is in wall cells and the flag is
  in the interior.
- `cities-open-loop` an incomplete ring around a wooden tower does not make a
  city; an enclosed castle does.
- `cities-capture-owner` `StructurePlacer.set_owner` on the city's tower makes
  `owner_of` follow the new owner.
- `cities-dissolve` erasing one free-form wall from a closed ring dissolves
  that city.
- `cities-water-escape` water and map edges are escapes, not barriers (design decision for #277); a U open to water does not make a city.
- `cities-client-keeps-list` a client tick does not clear the city list. The
  host decides cities in multiplayer (#498).

## How to get to it (user POV)

1. Host alone. The starting castle plot is already a city (stone walls
   enclose the flag); its walls show a blue tint.
2. Build a free-form wall ring around a wooden tower until it closes: the
   ring tints and the parchment map paints those walls. Open a gap and the tint
   goes away.

## Driving it with verify-flagoria helpers

Time cost: the six tests in
`tests/mechanics/conquest/test_cities.gd` take about 2.5 s together in
`tools/verify.sh` (~0.4 s each; ~2.5 s alone with `--only=` for all six,
against ~1.5 s for runner start-up). Drive about 20 s under xvfb.

- **Run (headless).** `godot --headless --path . --script res://tests/run_tests.gd -- --only=cities_closed_loop_makes_city,cities_open_loop_does_not,cities_capture_changes_owner,cities_dissolve_when_loop_breaks,cities_water_does_not_close,cities_client_keeps_list`.
- **Drive (live).** `bin/launch.sh drives/cities.gd --display` (under xvfb). Steps `start`, `closed`, `open`, `parchment`: `start_game()`, settle, `snapshot("start")` (castle city tint), place a wooden tower + closed free-form ring, `snapshot("closed")`, erase one wall cell, `snapshot("open")`, show parchment map, `snapshot("parchment")`, `done(true)`.
- **Proof.** Headers `-- test_cities_closed_loop_makes_city`, `-- test_cities_open_loop_does_not`, `-- test_cities_capture_changes_owner`, `-- test_cities_dissolve_when_loop_breaks`, `-- test_cities_water_does_not_close`, `-- test_cities_client_keeps_list` in the verify output with no `FAIL` after them. Drive snapshots `01-start`, `02-closed`, `03-open`, `04-parchment` under `--display`.

## Gotchas

- Water and map edges do not close a city (design decision for #277).
- Tower ring cells are not barriers; only free-form walls and `WALL_*` /
  `PALISADE_*` structure cells are.
- A client does not rebuild cities. The host sends the list (#498).
- A join receives the latest city list with the world snapshot. The host’s next geometry check publishes changes from the new starting castle to all peers.
