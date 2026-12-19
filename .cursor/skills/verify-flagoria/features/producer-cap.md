# Production building cap

Drive: drives/producer_cap.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/tuning/tuning.gd

Each kingdom can build up to 20 mines and 20 sawmills by default. The owning
player is the kingdom until teams exist. The Buildings tuning panel sets one
cap that applies to each kind independently.

At the cap, the build preview is red and shows **kingdom cap reached (20)**.
A refused attempt costs nothing. Loading a save or lowering the cap preserves
existing buildings.

- `test_producer_cap` purchases 20 mines and 20 sawmills and checks the refusal
  and balance on the next attempt for each kind.
- `test_place_sawmill_sync` checks the client's twentieth placement, the
  host's refusal message for the next request, and the matching peer counts.
- Drive `drives/producer_cap.gd` under xvfb. The fixture loads 20 owned sawmills,
  then uses the Buildings picker and a drag to a clear site beside a live tree.
  The `sawmill-cap-reached` capture shows the red preview and the cap message.
