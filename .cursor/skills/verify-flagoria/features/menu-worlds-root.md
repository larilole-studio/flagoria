# Main menu navigation

Drive: drives/menu_worlds_root.gd
Source: flagoria_main.gd
Source: Scripts/shell/MainMenu.gd
Source: Scripts/shell/menu_worlds.gd

The Flagoria root shows **Singleplayer**, **Join Server**, **Self-Host** and **Settings** in that order. Singleplayer and Self-Host both open Worlds until their dedicated screens land. Join Server opens the server picker. Worlds keeps saved-world actions and opens Map Settings. Join Server holds the address, Join and connection feedback. Settings offers the volume sliders and Customize HUD. Worlds also opens [Gameplay Settings](./settings-client.md).

The worlds list uses most of the screen. Actions sit in a slim column on the right, bottom-aligned for a landscape thumb.

Run `bin/launch.sh drives/menu_worlds_root.gd --display` from the verify-flagoria skill. Compare the six 1920×1080 captures and the portrait startup capture.

- `main-menu` shows the flag and framed Flagoria title, four stacked buttons with Singleplayer in gold, and the studio plaque over the seeded island.
- `main-menu-portrait` shows the same controls within the portrait margins.
- `worlds` shows the save list taking most of the space, with a slim right-hand column for Load, Delete, Rename, New world, Host, Map Settings, Gameplay Settings and Back.
- `gameplay-settings` shows the host gameplay controls. Back returns to Worlds.
- `map-settings` shows Map Generation. Back returns to Worlds, then Worlds Back returns to the root.
- `join-server` shows the Join Server title, space for a future hosted-server row above Saved servers, the username and Appearance controls, the address field, Join and Back. The status appears when there is a join error.
- `settings` shows the settings rows and Back returns to the root.

`test_main_menu_landscape_layout` checks the root labels, layout and destinations, and verifies that Escape and Android Back restore focus to the entry that opened each screen. `test_quit_prompt_on_back` covers the letter keyboard, nested navigation and the quit prompt.
