# Defense towers

Drive: drives/defense_tower.gd
Source: Scripts/mechanics/defense/tower_guns.gd
Source: Scripts/mechanics/defense/bolt_timing.gd
Source: Scripts/mechanics/structures/structure_art.gd

The bolt flight test checks the 150 px/s speed, 3 s (450 px) flight limit, and 0.16 s impact effect.

A player-owned flag tower shoots enemy players (#37), hostile mobs (#882) and enemy soldiers (#887). Wooden towers and castles place and capture. The host runs targeting and damage in `World/TowerGuns`. A tower picks the nearest living target in range that it can hit with a clear shot, excluding its owner, friendly soldiers and neutral traders. A silver-tipped pixel bolt starts at the tower flag and flies straight toward the target's position at launch. Its sprite uses the closest of eight headings. If the original target comes within 5 px of the bolt's path as it travels, the host applies damage through `PlayerHealth.take_damage` or `Mob.take_hit`. Otherwise the bolt reaches the aimed point without damaging the target. The host sends the impact point to peers for a brief spark. A late joiner receives bolts and sparks that are still active. Neutral (`0`) and mob (`-1`) owners do not shoot. The owner is read live, so a captured tower shoots for the new peer on the next tick. Existing replication carries player health, mob health and mob despawns to peers. Cooldown stays local to the host.

The sight ray starts 12 px out from the flag toward the target. A ray that starts on the flag hits the tower ring. The target's own body is not cover. A wall on the ray does not spend the cooldown of an anti-infantry tower. A [siege tower](tower-roles.md) can engage an enemy wall screening a hostile.

Range, damage and cooldown are host `GameSettings`, with menu rows under the mob spawn row: range 80 px (32–160, step 8), damage 1 (1–3), cooldown 1.5 s (0.5–5, step 0.1). The default cooldown is 1.5 s because a hit's invulnerability lasts 1.0 s. A client's settings file is not the match.

The buildable defense tower uses a three-quarter front view with a stone
base, timber deck and pointed roof (#827). Its two-shade banner reads blue
for the host, red for other players, grey for neutral and purple for mobs.
The 3×3 plot, south anchor at the default rotation, hero exits and center flag
continue to define the tower's gameplay. At half health the stone front
cracks. At zero health the sprite clears with the plot.

## Sub-features

- `tower-guns-target` the nearest other living player inside the range is hit; the owner is ignored even when closer; outside the range there is no shot.
- `tower-guns-cooldown` the gameplay test moves the target sideways after launch and checks for a miss. The next shot hits the stationary target once.
- `tower-guns-sight` a wall between the ring and the target suppresses the shot and does not spend the cooldown.
- `tower-guns-destruction` a standing tower fires while damaged. When health reaches zero, the host clears its cooldown and stops firing. See the [building health checks](./building-health.md).
- `tower-guns-owners` owners 0 and -1 do not shoot.
- `tower-guns-hostile-mobs` the unit test checks that a hostile mob can win over a farther enemy player, while the closer trader and owner are safe. It checks that cover and the cooldown prevent shots and that the tower ignores a mob outside its range.
- `tower-guns-enemy-soldiers` the unit test checks that a nearer friendly soldier is safe while the enemy takes the hit. The peer test trains a host soldier, orders it into a client tower’s range, observes damage and defeat on both peers, and checks the late joiner sees it removed.
- `tower-arrow-flight` the unit test checks equal speed over two distances, the flight cap and the spark duration. The peer test compares the live path and observes impact on both peers, then joins a third peer during a bolt flight and observes its impact on all three.
- `tower-gun-sync` the client places a tower with the existing request; the host, pinned inside 80 px, loses health on both peers; outside the range that health stays; the builder's health stays full; a late joiner sees the health.
- `tower-gun-mob-sync` in the two-player test, a slime walks from outside the host tower's range into it. Both peers see its HP change from 2 to 1 to 0 and then see it despawn. A late joiner receives the surviving mob and sees no defeated slime.

## How to get to it (user POV)

1. In Worlds, the tower range, damage and cooldown rows sit under Mob spawns. They are saved with the other gameplay settings. Only the host's values are used.
2. Host a match. The starting castle is a flag tower you own. When another player or a hostile mob enters its range with a clear line out of the ring, watch for the arrow in flight and the target's hurt animation.
3. Build a tower from the build picker. It shoots for you. After someone captures it, it shoots for them.

## Driving it with verify-flagoria helpers

The [wave defense drive](./wave-defense.md) shows a two-tower base during a raid on the host and a connected client.

- **Proof.** Headers `-- test_tower_guns`, `-- test_tower_guns_hostile_mobs`, `-- test_tower_arrow_flight`, `-- test_tower_guns_enemy_soldiers` and `-- test_tower_gun_two_players` with no `FAIL` after them.
- **Time cost.** Each tower unit test is about 0.4 s in `tools/verify.sh`. `test_tower_gun_two_players` runs once in `tools/verify.sh` and at the stress tier in the Netcode stress job. The mob phase adds about 3 s and the soldier phase adds about 6 s.
- **Drive (fixture).** `./.cursor/skills/verify-flagoria/bin/launch.sh drives/defense_tower.gd --display`. On seed 49, the offline host castle shoots a body named `2` on clear land south of the gate. The bolt aims at the body's position at release. The drive then moves that body to clear land beyond the firing range.
- **Look.** `tower-in-range.png` shows the second body at the gate and a bolt in flight from the castle flag before damage. `tower-impact.png` shows the spark and the hit at the gate. `tower-out-of-range.png` shows that body further south, with no new arrow, and its health unchanged.
- **Peer capture.** With scratch XDG data, config and cache directories, run `LP_NUM_THREADS=2 FLAGORIA_TOWER_ARROW_SHOTS=<existing-output-directory> xvfb-run -a godot --headless --max-fps 60 --path . --script res://tests/run_tests.gd -- --only=tower_gun_two_players`. The host and first client render their first arrow to `host.png` and `place.png`. Substitute `FLAGORIA_TOWER_SOLDIER_SHOTS` to capture the shot at the soldier instead.
- **Tower art.** The [build](./build-tower.md), [capture](./tower-capture.md)
  and [building health](./building-health.md) drives show the preview, red and
  blue banners before and after capture, and the intact, cracked and cleared
  states.

## Gotchas

- Do not start the line-of-sight ray on the flag. The tower ring blocks it and the tower never fires.
- Do not cache the owner when the tower is placed. Capture changes who it shoots.
- The client's saved range, damage and cooldown are not the match. The host reads its own `GameSettings`.
