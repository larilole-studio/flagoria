# Biome overlay

Drive: drives/biome_overlay.gd

Source: Scripts/ui/biome_overlay.gd
Source: Scripts/shell/game_settings.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/shell/MainMenu.gd

Turn on Show coordinates in Settings from the main menu or the in-game menu.
This device remembers the choice between sessions. In play, the overlay shows
this player's biome and tile coordinates. Bounded worlds also show the number
of tiles to the edge. The overlay uses 85% of its original panel and text size. F3 toggles the overlay for the current match without
changing the saved preference.

The display drive uses a 960×540 landscape viewport. It checks F3, taps Show
coordinates in the pause menu, verifies HUD clearance, and moves with the touch
stick while checking that the overlay follows the local player. The screenshots
show the checked setting and the overlay before and after walking. The drive can
also join a seeded host by setting `FLAGORIA_COORDINATES_CLIENT_PORT` to its port.
Expected time cost is about 10 seconds for the drive.
