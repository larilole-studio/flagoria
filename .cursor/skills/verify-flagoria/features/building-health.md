# Building health

Drive: drives/building_health.gd
Source: Scripts/mechanics/structures/building_health.gd
Source: Scripts/ui/building_health_display.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/structure_saves.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/combat/bomb_throws.gd
Source: Scripts/mechanics/tuning/tuning.gd
Source: Scripts/player/player_combat.gd
Source: Scripts/mechanics/mobs/raid_step.gd

Aim a sword or bomb at a named building owned by another side, the mobs, or
nobody. A sword hits a palisade in its arc first, then looks for the nearest building when the arc is clear of palisades. A bomb
damages a building once if its ellipse covers a footprint cell center. Your
own buildings take zero damage. In Tuning, the Buildings group sets HP per
type and sword damage. Bombs use their usual damage value.

Raiding mobs hit the target tower or ballista when they reach its footprint. Enemy soldiers use the same building health path. A tower continues shooting while it has HP. A damaged building shows a short team-colored health bar above its footprint.
Cracks appear at half health and become heavier at quarter health. At zero
HP the footprint and its collision are removed. Starting castles keep their
footprints at zero HP. The world save keeps remaining HP and omits destroyed
buildings. Older placements without HP start full.

`World/BuildingHealth` owns damage and replication. Its `Display` child draws
from detached placement snapshots and redraws when placement health, drawn
ground, or HP tuning changes.

## Verification

- **Unit seam.** `test_tuning_defaults_and_live_price` checks the registered
  defaults. `test_building_health_tuning` checks fallback HP and overrides. `test_building_health_save` checks neutral and mob ownership,
  damage and zero signals, starting castles, and the world-save round trip.
  `test_bomb_shot` checks that a blast hits a building once across several
  footprint cells and leaves a friendly tower at full health.
- **Defense destruction.** `test_destroyed_tower_stops_firing` checks enemy soldier damage, cooldown cleanup and the absence of shots after removal. `test_tower_raid_damage_two_players` shows a host tower damaging its raider while cracked, replicating the fall to the client, and the late joiner seeing the cleared footprint. The raid scenario uses a land footprint and land positions for the host, client and raider. The scenario adds about 12–18 s.
- **Peer scenario.** `test_building_health_two_players` checks that the host
  accepts a client's sword request, rejects a direct client-side damage call,
  sends remaining HP to a late joiner, and clears the whole footprint on all
  three peers after the client's bomb.
  `test_castle_siege_two_players` checks the client's sword damage, the host's
  owner-only alert, and the restored health that the live peers and a late
  joiner see after capture.
  `test_building_alert_owner_only` checks alerts only reach the owner.
- **Display drive.** Run `bin/launch.sh drives/building_health.gd --display`
  after Doctor. The fixture places a mob-owned wooden tower with 5 HP near
  spawn. Real mouse input aims and throws each of the three starter bombs. Expect `tower-full` to show the
  intact tower, `tower-cracked` to show a purple bar and heavy cracks, and
  `tower-destroyed` to show the cleared footprint after the last blast.
