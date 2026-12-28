# Main menu

Drive: drives/menu_worlds_root.gd
Source: Scripts/shell/MainMenu.gd

The startup screen shows a seeded island and castle behind a framed Flagoria banner and the larilolé-studio plaque. The main menu opens with **Singleplayer**, **Join Server**, **Self-Host** and **Settings**. Singleplayer and Self-Host currently open Worlds, and Join Server opens the server picker. Worlds lists saves and offers Host and [Map Settings](./map-settings-panel.md). Join Server contains the [saved-server list](./saved-servers.md), join address, Join and any connection status. Settings opens the Music and Sound effects sliders and [Customize HUD](./hud-customize.md). Worlds also contains a scrollable Gameplay column for Mob spawns, tower range, damage and cooldown, and raid controls. See [Client settings](./settings-client.md) for the preview and settings screenshots. See [Main menu navigation](./menu-worlds-root.md) for the player path and screenshots. The tower rows are the host's TowerGuns settings ([Defense towers](./defense-towers.md)).

## Sub-features

- `menu-theme` `art/ui/main_menu_theme.tres`, applied in `flagoria_main.tscn`.
- `menu-host-join` Host and Join buttons; enter `localhost` to join a host on the same machine on UDP `9786`. A [blank address](./join-no-ip.md) shows `Enter the host's IP address`. A hostname or IPv4 address may add `:port` (see [Join an address with an optional port](./join-port.md)). Tapping the address opens the on-screen letter keyboard (see [Touch controls](./touch-controls.md)).
- `menu-volume` Music and Sound effects sliders (see `audio.md`).
- `menu-mob-rate` Mob spawns slider (`MobRateRow`, `Scripts/shell/game_settings.gd`): 0.5 to 3.0 in 0.25 steps, default 2.0, saved in user settings section `gameplay`. Only the host's rate places mobs (see [Mobs](./mobs.md)).
- `menu-raids` Rows under that slider: raids on or off (off by default), interval, group size and radius. See [Mob raids](./mob-raid.md).
- `menu-sfx` every button plays the UI click, Back plays back (see `audio.md`).
- `menu-quiet-log` unhandled input on the menu logs no InputMap errors.
- `menu-quit` Android back closes the keyboard or steps out of a submenu. On the root or during a match, back asks before quitting. Window close also asks before quitting (see [In-game menu and quit prompt](./ingame-menu.md)).

## How to get to it (user POV)

- Launch the game. The boot splash shows the framed floating island and gold Flagoria title, with larilolé-studio and Made with Godot stacked and centered below the title. The dark teal artwork edges blend into the window fill when the aspect ratio changes. The main menu opens when loading finishes.

## Driving it with verify-flagoria helpers

- **Layout test.** `test_main_menu_landscape_layout` checks the four root buttons, each submenu and the Back buttons at 2400×1080 and 480×270. It also checks the root button arrangement and margins in portrait.
- **Proof.** Each header `-- test_audio_settings`, `-- test_dedicated_server_join`, `-- test_mob_spawn_rate`, `-- test_main_menu_letter_keyboard`, `-- test_main_menu_input_no_log_spam` (runs a separate headless process, ~2 s) appears in the log, no `FAIL` line follows it, and the run ends with `All tests passed.` and `Verification passed.`

## Gotchas

- The startup island texture uses altitude seed 43 and seed 42 for moisture, temperature, items and biomes. The capture uses island radius 32, no archipelago spacing and no day/night cycle. The camera is zoomed to 0.29 and offset by (−385, −45) world units from the neutral castle.
- The theme's Button styles are checked by `verify-generators` (`PASS menu theme (5 Button styles) used by the main menu`). For visual review, use the [main menu navigation drive](./menu-worlds-root.md).
- `verify-generators` checks the boot splash image and settings. To review the splash itself, capture the game window during startup. The navigation drive begins after the splash has cleared.
