# Player armour

Drive: drives/player_armour.gd
Source: Scripts/player/player_health.gd
Source: Scripts/player/player.gd
Source: Scripts/ui/hearts_hud.gd
Source: Scripts/ui/trader_panel.gd
Source: Scripts/mechanics/npcs/trader_post.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/saves/player_save.gd
Source: Scripts/net/player_sessions.gd

The Trader sells one shield heart for 5 wood or two for 10. A Ruined Kingdom's first claimant gets one shield heart automatically. The pickup animation plays when armour is granted, and the hero wears a small silver shield while protected. Damage spends shield half-hearts first. Red-heart regeneration never restores shields.

- **Displayed fixture.** Walk to the Trader and buy two shield hearts. Review `trader-armour-offers` and `shield-hearts-full`. A seeded slime then lands normal contact hits. Review `shield-heart-half` and `shield-hearts-broken` for the silver hearts depleting while all red hearts remain full.
- **Two peers.** `test_player_health_sync` covers the late state reply, server-only mutations, damage overflow, regeneration and respawn.
- **Save.** The player-save round trip and legacy-default tests cover persisted half-hearts and old or invalid save data.
- **Acquisition.** The Trader authority and citadel scoped-claim tests cover purchase charges and the one-time reward.
