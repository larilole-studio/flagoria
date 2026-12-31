# Bomb ammo and aim sensitivity

Drive: drives/bomb_ammo.gd
Source: Scripts/player/player_health.gd
Source: Scripts/player/player_combat.gd
Source: Scripts/player/attack_aim.gd
Source: Scripts/mechanics/combat/bomb_throws.gd
Source: Scripts/mechanics/npcs/trader_post.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/ui/trader_panel.gd
Source: Scripts/ui/tool_wheel.gd
Source: Scripts/saves/player_save.gd
Source: Scripts/shell/game_settings.gd
Source: Scripts/shell/ingame_menu.gd

Each player starts with 3 bombs and can carry 50. Accepted throws cost one bomb. At zero, the tool disc shows 0 and the attack disc uses disabled art. Ammo carries through death, world saves, and reconnects. A Trader bundle costs eight wood and grants up to three bombs. The Trader refuses purchases at capacity. The first claim of a Ruined Kingdom grants up to two bombs to the capturing player.

Touch aim reaches full range at a 220 px drag with the default sensitivity. The response starts gently after the dead zone. In the pause menu, Settings offers Bomb Aim Sensitivity from 50% to 200% as a local device preference. Mouse aiming follows the cursor.

- **Host seams.** `test_bomb_cooldown` uses up the starting ammo, then checks that the next valid throw is refused. `test_trader_authority` checks the purchase, partial restock, and a refusal at capacity. `test_early_ruins_claimed_save` checks the loot on a real claim. No new waits.
- **Save seam.** `test_player_save_round_trip` covers the restored ammo count. No new waits.
- **Two peers.** `test_bomb_two_players` checks that both replicas agree on which player's ammo each throw spent. No new waits.
- **Aim seam.** `test_bomb_drag_strength` checks the curve and scaling. Under 1 s.
- **Displayed drive.** Expect `bomb-ammo-start` to show 3 on the bomb disc, `bomb-ammo-restock` to show the Trader receipt and 6, `bomb-ammo-thrown` to show a fused pot and 5, and `bomb-aim-sensitivity` to show the adjusted slider. About 10–20 s.
