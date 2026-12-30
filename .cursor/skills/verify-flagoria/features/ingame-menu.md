# In-game menu and quit prompt

Drive: drives/combat_hud.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/shell/quit_prompt.gd

The in-game menu button (three bars, top right) or Esc opens a Pause panel with Resume, Scores, Customize HUD, Settings and Main menu. Singleplayer also shows Save, Self-Host shows Save hosted world, and admins see Admin. Nothing is paused, locally or for other players. The Android back button or a window close asks "Do you want to quit?" first.

## Sub-features

- `menu-panel` `InGameMenu` (`Scripts/shell/ingame_menu.gd`): `MenuButton` opens `MenuPanel`; Resume (`ui_back` sound) or Esc at the top level closes it; on the main menu Esc does nothing. An open panel covers the map, so pinch zoom does not reach it. While it is open, touch aim and swings do not start.
- `menu-scores` Scores closes the menu and opens the [points scoreboard](./points-scoreboard.md).
- `menu-save` Save in Singleplayer and Save hosted world in Self-Host write this match's world save (see [Map save files](./map-save.md)). The status shows `Saved: MM-DD HH:MM`. Saving again replaces that file. A new match gets a new file. Joined clients have no Save action.
- **Settings** opens the Music and Sound effects sliders. Changes take effect immediately and are saved on this device. The main menu shares these settings. Back returns to Pause.
- **Admin** opens [resource grants](./admin-grant-resources.md) and [Tuning](./tuning-panel.md). The host can also open [Map Settings](./map-settings-panel.md) from Admin.
- `menu-leave` Main menu leaves the session and goes back to the main menu.
- `quit-prompt` `Scripts/shell/quit_prompt.gd` shows the centered, shell-themed “Do you want to quit?” dialog over the dimmed world on back or window close. Cancel or Esc dismisses it while the match keeps running. Quit closes the network session before exiting.

## How to get to it (user POV)

- Start a world, tap the three-bar button, open Settings and adjust Music volume, then go Back and try Resume, Scores and Main menu. Try Save in Singleplayer or Save hosted world in Self-Host. Press back on Android to open the quit prompt.

## Driving it with verify-flagoria helpers

Time cost: the menu suite takes about 2 s alone with `--only=`. The client test adds a local ENet handshake.

- **Proof.** Headers `-- test_ingame_menu_open_resume`, `-- test_ingame_menu_save`, `-- test_ingame_menu_leave`, `-- test_ingame_menu_client_has_no_save`, `-- test_quit_prompt_on_back` with no `FAIL` after them. The save test checks the Singleplayer label and save result, the leave test checks the Self-Host label and Pause Settings, and the client test checks that a connected client can open Pause without seeing Save.
- **Drive (live).** `bin/launch.sh drives/combat_hud.gd` clicks the menu button, checks a touch aim does not start and no swing happens under the panel, captures `menu-open` with the top-level buttons and `pause-settings` with both sliders and Back. It verifies that Back returns focus to Settings, Enter reopens it, and Escape returns to Pause before clicking Resume. `bin/launch.sh drives/chop_trees.gd --seed 49` saves through the panel (see [Chop trees (live drive)](./chop-trees.md)). `combat_hud` takes ~3 s.
- **Multiplayer evidence (live).** Run the [two-player Host/Join drive](./two-player-host-join.md) under Xvfb. Compare `host-menu` with Save hosted world and `client-menu` without a Save action. Each half adds one capture.
- **Quit proof (live).** `bin/launch.sh drives/combat_hud.gd --display` captures `quit-confirmation` and checks that Cancel and Quit fit inside the dialog and viewport, and the dimmer blocks clicks on the menu button. It dismisses the dialog with Cancel and Esc, then confirms that Quit closes the network session.

Run the display drive at all four window sizes from the repository root.

```sh
for size in 1920x1080 2400x1080 960x540 1080x1920; do
  VERIFY_WINDOW_SIZE="$size" ./.cursor/skills/verify-flagoria/bin/launch.sh drives/combat_hud.gd --display
done
```
