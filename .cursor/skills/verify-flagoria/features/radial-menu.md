# Shared radial menu

Drive: drives/radial_menu.gd
Source: Scripts/ui/radial_menu.gd
Source: Scripts/player/player_camera.gd
Source: Scripts/player/player.gd

The centered B2 ring blurs and dims the match. The hub is open and every wedge contains an icon and label. A single tap highlights a choice and explains it in the left panel. When a choice has a cost, the panel shows HUD resource icons and amounts. An amount in shortage appears in red when the caller provides an inventory. Two taps on the same wedge confirm it. Tap outside the ring or press Escape to dismiss.

The shared component also provides directional highlighting for hold-to-select callers. The caller owns its gesture and the overlay captures events until it closes.

## Live menus

- Buildings lists Plank, Wall, Tower, Castle, Guard, Barracks, Mine, Sawmill
  and Stone wall around the ring, with Demolish as a single-tap side action.
- Orders lists Follow, Move to, Hold, Attack, Guard and Regroup. Move to,
  Attack and Guard arm a long press to choose the target on the map.
- The Tool Wheel uses the same ring with a hold-and-release gesture.

The [paired Interact drive](./interact-mode.md#paired-drive) uses the live
client openers and checks resulting state on the host and client.

## Proof

Run `bin/launch.sh drives/radial_menu.gd --display`. The live match fixture checks touch explanation and confirmation, mouse selection, Escape, and input capture against the in-match HUD. Compare `match-before` and `open-explanation` for the backdrop, open hub, and selected wedge. Time cost is about 15 seconds for the drive.
