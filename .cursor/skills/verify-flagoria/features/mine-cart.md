# Mine cart animation

Drive: drives/mine_cart.gd
Source: Scripts/mechanics/structures/mine_cart.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/world/world_chunks.gd
Source: Scripts/mechanics/building/build_preview.gd
Source: Scripts/mechanics/building/build_placement.gd
Source: Scripts/mechanics/building/build_tool_row.gd
Source: Scripts/ui/round_hud_style.gd

The paired fixture selects Medium and designates the signed client as a world admin so it can grant its own starting wood through the menu.

The mine’s boulder and short timber frame stand 28 px tall on a 3×2 plot.
The cart runs along the southern row. The picker and placement preview use
the parked pose. While the mine can deliver stone, its cart plays a 20-frame
loop at 5 fps. When the owner is disconnected, it holds frame 12.

- The display drive opens Buildings and places a mine from the client. Both
  peers capture frames 7, 12 and 18. The cart should be farther out at frame 7
  than at frame 18. The client HUD rises from zero to four stone after one
  cycle. After the client leaves, the host captures frame 12 at rest, then
  saves and reloads the same parked mine through Worlds.
- `test_mine_cart_lifecycle` checks the sheet slices, playback settings,
  footprint alignment, and sprite removal through the construction seam.
- `test_mine_cart_late_join` checks that a real join snapshot shows producing
  and idle mines on both peers, and that the host parks a cart when its owner disconnects.

The paired display drive starts the guest with fixture resources. It places
through Buildings and checks the real placement debit and production credit.
