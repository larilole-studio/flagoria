# Wood-to-stone wall upgrades (#960)

Drive: drives/wall_upgrade.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/structures/structure_saves.gd

Open **Buildings → Stone wall** and tap an owned wooden segment within reach.
The upgrade costs four stone and adds three HP, raising a full wall to nine HP. The owner and gate state carry over, and corners
and junctions use the existing stone pieces. Existing damage carries over
when maximum health rises from three to six.
An insufficient balance, an unowned segment or an existing stone wall refuses
the purchase without spending resources.

The player-path drive captures the price, a refusal, a successful purchase and
the upgraded wall standing after three sword hits. The two-player
`test_wall_upgrade_two_players` exercises a client's request and charge on a
damaged gate, then checks its material, gate shape and health after late join
and host restart.
