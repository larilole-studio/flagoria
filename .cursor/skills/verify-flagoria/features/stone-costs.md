# Stone building costs (#724)

Drive: drives/stone_costs.gd

Source: Scripts/mechanics/building/build_costs.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_preview.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/building/construction_remover.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/interact/interaction.gd
Source: Scripts/mechanics/trees/inventory.gd
Source: Scripts/ui/hud_tool_row.gd

| Building | Price | Demolish refund |
|---|---|---|
| Castle | 95 wood + 70 stone | 47 wood + 35 stone |
| Barracks | 42 wood + 24 stone | 21 wood + 12 stone |

Open Buildings and single-tap Barracks, Plank and Sawmill to see a split,
wood-only and stone-only price. The left panel uses the HUD resource icons
and displays scarce amounts in red. Tap outside the ring to dismiss it. Reopen Buildings, double-tap Barracks, and drag it to a clear
site.
The drive grants wood through the in-game menu and captures the red preview
with a stone icon and a numeric shortfall of 10. Release leaves the site empty.
After Max resources, the green preview shows the log icon with 20 and the
stone icon with 10. Release places the barracks and takes both resources.
The drive checks that the Rotate disc and the cost strip stay at the bottom
edge and clear of the placement target in both previews.
Switch to Demolish and hold a tap on the barracks to see the refund, with
the log icon next to +10 and the stone icon next to +5.
Release removes it and updates both counters. Time cost is about 15 seconds
under xvfb.

The public placement seam checks wood-only, stone-only and combined shortages
in `test_building_seam_placement`. The cost table and rounded refunds are covered
by `test_build_cost_table`. The existing `test_castle_build_two_players` and
`test_barracks_build_two_players` send an
underfunded request to a valid site, then fund the same site and check both
peers' balances and shared placement. The host prices the build and deducts
outstanding charges from the buyer's reported balance before accepting a
request. Inventories remain peer-owned. The existing peer scenarios use their
current time budgets.
