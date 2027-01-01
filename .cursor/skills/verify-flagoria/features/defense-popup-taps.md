# Tap castle and tower upgrades

Drive: drives/defense_popup_taps.gd
Source: Scripts/mechanics/conquest/land_score.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_tap.gd
Source: Scripts/player/map_zoom.gd
Source: Scripts/ui/production_upgrade_popup.gd

Tap an owned castle in reach or an owned tower to open its anchored upgrade
popup. The building body and raised roof are both tap targets. A tower tap
also shows its range. Sword and Chop both allow inspection. Tap clear ground
to dismiss the popup and ring.

The drive joins a seeded dedicated WebSocket server at 960×540. It places a
tower near the castle, buys two upgrades for each, and taps both buildings
repeatedly after upgrading, after the tower repels a raider, and after
reconnecting with a new peer ID. It checks restored ownership and levels and
captures `phone-castle` and `phone-tower-range` with the upgrade actions in
bounds. Run without `--display` for the same tap assertions headlessly.

Time cost: about 25 seconds headless or up to two minutes under Xvfb.
