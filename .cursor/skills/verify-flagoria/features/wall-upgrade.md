# Wall and gate upgrades (#1281)

Drive: drives/wall_upgrade.gd
Source: Scripts/ui/wall_upgrade_popup.gd
Source: Scripts/player/attack_aim.gd
Source: Scripts/mechanics/building/build_costs.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/walls/wall_progression.gd
Source: Scripts/mechanics/structures/structure_saves.gd

Choose **Wall** in Buildings to place level 1 wooden segments. Tap an owned wall
or gate in reach to see its current level and the wood and stone cost for the
next level. Upgrade a connected run one segment at a time. An unaffordable
upgrade stays visible and dimmed. Double-click or double-tap toggles a gate.

Walls and gates use wooden palisades at levels 1–5, stone with iron-banded
posts at levels 6–10, and dark Ironbound masonry with battlements and arched
gates at levels 11–15. Maximum HP increases by 2 or 3 per upgrade. The owner,
gate state, and HP already lost carry over. Older palisades load at level 1 and
older stone walls at level 6.

The player drive builds one connected run and photographs a gate in each tier
side by side. It also captures the disabled upgrade when short on resources
and the next-level price on an Ironbound gate.

`test_wall_upgrade_two_players` checks the costs, HP milestones, and level
cap on a damaged gate, then checks the result on late join and host restart.
`test_cities_closed_loop_makes_city` checks the enclosure stays closed across
the material change. `test_wall_health_damage_and_save` covers legacy saves.
The [wall health drive](./wall-health.md) verifies damage feedback.
