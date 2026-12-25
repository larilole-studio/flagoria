# Freestanding castle perimeter

Drive: drives/freestanding_walls.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/conquest/cities.gd

Choose Wall and use Position and Place on clear ground away from the castle.
Use Extend to complete a closed perimeter with a courtyard between the
palisade and the castle. The outer wall takes the castle city's colour, and
courtyard cells inside the flag's range contribute to land score. An opening
in the perimeter leaves the castle's original enclosed plot. Tap an owned
segment in interact mode to make a gate you can pass through. The gate keeps
the city enclosed. Walls that touch the castle or a tower still draw their
existing joins.

- **Displayed drive.** Run `bin/launch.sh drives/freestanding_walls.gd --display`.
  The seed uses Home Island with the generated starter grove disabled.
  Check `freestanding-starter` for the separated first block,
  `closed-castle-city` for the tinted perimeter and visible courtyard,
  and `perimeter-gate` for the converted gate. The drive checks that the
  owner can walk through the gate and the courtyard still scores.
- **Construction and sync.** `building_seam_runs` checks the placement
  rules and the charge. `city_change_two_players` checks that the host
  accepts the client's detached first side and sends the enclosure to
  connected and late-joining players.
- **Save/load.** `test_freestanding_castle_city_save_reload` checks the saved
  walls, city ownership and covered land. Breaking the restored outer ring
  brings its land score back to the original castle plot.
