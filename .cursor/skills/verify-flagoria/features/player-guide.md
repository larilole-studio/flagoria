# Player Guide

Drive: drives/player_guide.gd
Source: Scripts/shell/MainMenu.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/shell/player_guide.gd
Source: Scripts/shell/player_guide_data.gd

## Player path

Open **Player Guide** from the main menu or from the in-game Menu. Choose
**Sieges** under **Combat & castles**. Use **Back** from the article and close
the guide to return to the menu that opened it. The article scrolls in the
space below its navigation controls.

## Proof

- **Automated UI test** `test_player_guide` opens the bundled index without
  connecting to a server, checks title and body search, clears an empty result,
  opens Sieges by ID, checks rule values and verifies both return paths.
  Time cost is under 1 s.
- **Displayed drive** captures the index, the Sieges article and the guide
  opened over Pause at 960×540. It uses menu clicks and Escape from the article.
  Allow about 20 s for the drive including world generation.
