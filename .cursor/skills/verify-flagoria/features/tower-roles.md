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

Each default bomb deals 6 damage per wall cell in the blast. Two bombs leave
full-health wooden walls at 2 HP. The blast still deals 2 damage to enemy units
and named buildings. Custom bomb damage uses three times the configured damage
against free-form walls.

## Proof

- `test_tower_siege_role` checks wall and unit HP at Lv 1, 6 and 15 through the
  host tower tick. Existing upgrade save and late-join tests cover the stored
  levels that determine each role.
- `test_bomb_shot` uses the host throw to check two blast impacts on two walls.
- `tower_roles.gd` stages the firing lane and Lv 5 tower. It throws two bombs and
  captures the surviving walls, then buys Lv 6 and captures the role change and
  wall breach. The existing upgrade drive checks tooltip bounds.

Time cost is under a second for tower assertions, about 2 seconds for the second
bomb, and about 10 seconds for the display fixture.
