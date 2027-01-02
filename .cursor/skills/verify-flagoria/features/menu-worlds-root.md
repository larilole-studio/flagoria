# Main menu navigation

Drive: drives/menu_worlds_root.gd
Source: flagoria_main.gd
Source: Scripts/shell/MainMenu.gd
Source: Scripts/shell/menu_worlds.gd

The Flagoria menu offers **Singleplayer**, **Multiplayer**, **Settings**, and [**Player Guide**](./player-guide.md). Singleplayer opens the saved-world picker with Map Settings and [Gameplay Settings](./settings-client.md). Multiplayer opens Join Server directly. The screen shows saved servers, the address field, and connection feedback. Back returns to the main menu. Settings offers the volume sliders and Customize HUD.

The worlds list uses most of the screen. Actions sit in a slim column on the right, bottom-aligned for a landscape thumb.

Run `bin/launch.sh drives/menu_worlds_root.gd --display` from the verify-flagoria skill. Compare the six 1920×1080 captures and the portrait startup capture.

- `main-menu` shows the flag and framed Flagoria title, four stacked buttons with Singleplayer in gold, and the studio plaque over the seeded island.
- `main-menu-portrait` shows the same controls within the portrait margins.
- `singleplayer` shows the save list and a slim right-hand column for Load, Delete, Rename, New world, Map Settings, Gameplay Settings and Back.
- `gameplay-settings` shows the local gameplay controls. Back returns to Singleplayer.
- `map-settings` shows the Map Generation controls. Back returns to Singleplayer, then Back returns to the root.
- `join-server` shows the Join Server title, Saved servers, username and Appearance, the address field, Paste, Join, and Back.
- `settings` shows the settings rows and Back returns to the root.

`test_main_menu_landscape_layout` checks the root labels, layout and destinations, and verifies that Escape and Android Back restore focus to the entry that opened each screen. `test_quit_prompt_on_back` covers the letter keyboard, nested navigation and the quit prompt.
