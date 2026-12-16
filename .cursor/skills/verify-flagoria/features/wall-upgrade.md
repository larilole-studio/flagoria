# Wood-to-stone wall upgrades (#960)

Drive: drives/wall_upgrade.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/structures/structure_saves.gd

Open **Buildings → Stone wall** and tap an owned wooden segment within reach.
The upgrade costs four stone and adds three HP, raising a full wall from six
to nine HP. The owner, gate state and existing damage carry over. Corners
and junctions use the existing stone pieces.
An insufficient balance, an unowned segment or an existing stone wall refuses
the purchase without spending resources.

The player-path drive captures the price, a refusal, a successful purchase and
the upgraded wall standing at six HP after three sword hits. The two-player
`test_wall_upgrade_two_players` exercises a client's request and charge on a
damaged gate, then checks its material, gate shape and health after late join
and host restart.
