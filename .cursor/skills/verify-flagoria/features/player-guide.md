# Player Guide

Drive: drives/player_guide.gd
Source: Scripts/shell/MainMenu.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/shell/player_guide.gd
Source: Scripts/shell/player_guide_data.gd
Source: Scripts/ui/world_tooltip.gd
Source: Scripts/ui/production_upgrade_popup.gd
Source: Scripts/ui/foundation_finish_popup.gd
Source: Scripts/ui/wall_upgrade_popup.gd
Source: Scripts/mechanics/defense/defense_upgrades.gd
Source: Scripts/ui/siege_tips.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/mechanics/conquest/siege_windows.gd

## Player path

Open **Player Guide** from the main menu or from the in-game Menu. Choose
**Sieges** under **Combat & castles**. Use **Back** from the article and close
the guide to return to the menu that opened it. The article scrolls in the
space below its navigation controls.

Tap **?** on a building panel to open the matching article or the guide index.
The home castle links to **Sieges**. On the first visit to a protected home
perimeter and the first siege at your own home, a local tip offers **Sieges**
and **Dismiss**. Each tip is saved as seen when shown. Close the guide from a
building or tip to return straight to the match.

## Proof

- **Automated UI test** `test_player_guide` opens the bundled index without
  connecting to a server, checks title and body search, clears an empty result,
  opens Sieges by ID, checks rule values and verifies the menu return paths.
  It also checks the castle and building routes, both siege tips and seen
  state after reloading the match UI. Allow about 2 s.
- **Displayed drive** captures the index, the Sieges article and the guide
  opened over Pause at 960×540. The `castle-guide-help` and `siege-guide-tip`
  screens show the contextual entries in the match. The drive opens both
  links and closes each directly to gameplay. Allow about 25 s including
  world generation.
