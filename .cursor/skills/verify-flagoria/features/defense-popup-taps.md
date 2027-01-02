# Castle and tower taps and range holds

Drive: drives/defense_popup_taps.gd
Source: Scripts/mechanics/conquest/land_score.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_tap.gd
Source: Scripts/player/attack_aim.gd
Source: Scripts/player/map_zoom.gd
Source: Scripts/ui/production_upgrade_popup.gd

Tap an owned castle in reach or an owned tower to open its anchored upgrade
popup. Hold a finger or the left mouse button still for about 0.4 seconds on a
castle or tower to toggle its range. The building body and raised roof are
both targets. Sword and Chop both allow inspection. Dragging or starting a
pinch cancels a hold. Tap clear ground to dismiss the popup and ring.

The drive joins a seeded dedicated WebSocket server at 960×540. It places a
tower near the castle, toggles both rings with touch and mouse, and checks
that dragging away and back or pinching does not trigger a tap or hold. It captures
`phone-tower-range-on`, `phone-tower-range-off`, `phone-castle-range-on`, and
`phone-castle-range-off`. It buys two upgrades for each and taps both buildings
repeatedly after upgrading, after the tower repels a raider, and after
reconnecting with a new peer ID. It checks restored ownership and levels and
captures `phone-castle` and `phone-tower` with the upgrade actions in
bounds. Run without `--display` for the same tap assertions headlessly.

Time cost: about 25 seconds headless or up to two minutes under Xvfb.
