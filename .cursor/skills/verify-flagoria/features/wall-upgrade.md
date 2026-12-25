# Wood-to-stone wall upgrades (#1261)

Drive: drives/wall_upgrade.gd
Source: Scripts/ui/wall_upgrade_popup.gd
Source: Scripts/player/attack_aim.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/structures/structure_saves.gd

Choose **Wall** in Buildings to place wooden segments. In normal play, tap
an owned wooden wall or gate within reach, then press **Upgrade to stone** in the
popup. Upgrade a connected run one segment at a time. Double-click or
double-tap still toggles the gate.

Each upgrade costs four stone and adds three HP, raising a full wall from six
to nine HP. The owner, gate state and existing damage carry over. Corners
and junctions use the existing stone pieces. The action stays visible and
disabled when the player is short on stone.

The displayed player drive captures the single Wall option, a wooden wall,
its gate after a double-tap, the price and shortage, and the converted stone
gate. It checks the HP, owner and stone charge through gameplay input.
Expect about 10 seconds for the drive.

The two-player `test_wall_upgrade_two_players` checks the client's request
and charge on a damaged gate, then checks the material, gate shape and health
after late join and host restart.

The bounds checks in `test_wall_gate_pointer_gestures` cover four viewport sizes.
`test_cities_closed_loop_makes_city` checks that upgrading a segment preserves
the enclosure. `test_wall_health_damage_and_save` loads a legacy stone wall
with no owner or saved HP. These additions take under a second in verify.
