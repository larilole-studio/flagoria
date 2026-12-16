# Ballista upgrade

Drive: drives/tower_upgrade.gd

Source: Scripts/mechanics/defense/defense_stats.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/mechanics/structures/structure_art.gd

Buildings offers one defense tower. Place it for 10 wood and select its flag.
The first upgrade costs 10 wood and 8 stone. The final upgrade costs 20 wood
and 16 stone and gives the tower the Ballista tint and a default 128 px range.

- `test_ballista_firing_stats` checks the final upgrade's range, damage, cooldown and max HP.
- `test_legacy_ballista_restores_as_upgraded_tower` loads a legacy placement with its health and team preserved.
- `test_ballista_placement_two_players` checks that the host, builder and late joiner see the same final level, tint, health and range.
- The display drive captures the single defense tower menu entry, the first upgrade and `ballista-level-3.png` after the final upgrade.

See [Defense tower upgrades](./defense-upgrades.md) for the shortage and raid checks.
