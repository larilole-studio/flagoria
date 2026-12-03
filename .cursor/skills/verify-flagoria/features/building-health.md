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

Tests:
- `test_bomb_shot`
- `test_building_alert_owner_only`
- `test_building_health_save`
- `test_building_health_tuning`
- `test_building_health_two_players`
- `test_castle_siege_two_players`
- `test_destroyed_tower_stops_firing`
- `test_tower_raid_damage_two_players`
- `test_tuning_defaults_and_live_price`
