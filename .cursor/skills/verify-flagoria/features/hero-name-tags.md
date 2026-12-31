# Hero name tags

Drive: drives/hero_name_tags.gd
Source: Scripts/player/player.gd
Source: Scripts/player/unit_appearance.gd
Source: Scripts/net/player_sessions.gd

Named heroes display a player-colored username beside their chosen emblem.
The tag follows the hero, keeps a readable size when the camera zooms, and
draws below the HUD. A player who selected no emblem shows just their name.

The `test_dedicated_session_smoke` scenario checks both clients' own and remote
names and colors after the second client joins. The displayed fixture joins a
dedicated server after another player. Review `default` and `pinch` at 960×540
for both names and emblems and clear HUD controls.

Time cost: about 15 seconds for the drive, with no additional stress processes.
