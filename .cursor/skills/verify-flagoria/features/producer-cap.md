# Production building cap

Drive: drives/producer_cap.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/tuning/tuning.gd

The upper bound is 20 mines and 20 sawmills per kingdom. The Buildings tuning
panel can lower that bound. [Territory slots](./producer-slots.md) usually bind
before it. The owning player is the kingdom until teams exist.

At the cap, the build preview is red and shows **kingdom cap reached (20)**.
A refused attempt costs nothing. Loading a save or lowering the cap preserves
existing buildings.

- `test_producer_cap` loads 20 mines and 20 sawmills and checks the refusal
  and balance on the next attempt for each kind.
- `test_place_sawmill_sync` checks a client’s first purchase, the host’s refusal after loading 20 owned
  sawmills, and the matching peer counts.
- Drive `drives/producer_cap.gd` under xvfb. The fixture loads 20 owned sawmills,
  then uses the Buildings picker and a drag to a clear site beside a live tree.
  The `sawmill-cap-reached` capture shows the red preview and the cap message.
