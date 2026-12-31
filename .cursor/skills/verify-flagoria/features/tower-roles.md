# Tower roles and wall damage

Drive: drives/tower_roles.gd
Source: Scripts/mechanics/defense/defense_stats.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/mechanics/defense/tower_guns.gd
Source: Scripts/mechanics/combat/bomb_throws.gd

Lv 1–5 towers fire on exposed infantry and respect wall cover. They deal
1–5 damage per shot with matching settings at their defaults. At Lv 6, the
tower switches to siege defense. Its range and health grow, and unit damage
returns to 3 per shot. If it has no clear target, it can aim at an enemy
free-form wall screening a hostile in range. Lv 6–10 deals 6 wall damage per
shot. Lv 11–15 deals 10. Towers leave friendly and neutral walls alone. The
upgrade menu shows the tradeoff before purchase and the active role afterwards.

A default throw reaches 88 px, with another 40 px of horizontal splash. A
level-one tower fires at 152 px, so an exposed bomber within splash reach can
take return fire. A full-health level-one tower has 40 HP and takes 2 damage per
bomb, or 20 direct blasts. Free-form wall cells take twice the configured bomb
damage, 4 by default. Two bombs leave a full-health wooden wall at 6 HP.

## Proof

- `test_tower_siege_role` checks wall and unit HP at Lv 1, 6 and 15 through the
  host tower tick. Existing upgrade save and late-join tests cover the stored
  levels that determine each role.
- `test_bomb_shot` uses the host throw to check two blast impacts on two walls.
- `test_bomber_under_tower_fire` checks that an exposed bomber at maximum splash
  reach takes return fire and that the tower survives all three starter bombs.
- `tower_roles.gd` stages the firing lane and Lv 5 tower. It throws two bombs and
  captures the surviving walls, then buys Lv 6 and captures the role change and
  wall breach. The existing upgrade drive checks tooltip bounds.

Time cost is under a second for tower assertions, about 2.5 seconds for the
second wall blast, about 6.5 seconds for the bomber scenario, and about 10 seconds
for the display fixture.
