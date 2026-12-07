# In-game menu and quit prompt

Drive: drives/combat_hud.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/shell/quit_prompt.gd

The in-game menu button (three bars, top right) or Esc opens a Pause panel with Resume, Save, Scores, Customize HUD, Settings and Main menu. Admins also see Admin. Nothing is paused, locally or for other players. The Android back button or a window close asks "Do you want to quit?" first.

## Sub-features

- `menu-panel` `InGameMenu` (`Scripts/shell/ingame_menu.gd`): `MenuButton` opens `MenuPanel`; Resume (`ui_back` sound) or Esc at the top level closes it; on the main menu Esc does nothing. An open panel covers the map, so pinch zoom does not reach it. While it is open, touch aim and swings do not start.
- `menu-scores` Scores closes the menu and opens the [points scoreboard](./points-scoreboard.md).
- `menu-save` Save writes this match's world save (see [Map save files](./map-save.md)) and the status shows `Saved: MM-DD HH:MM`. Saving again replaces that file. A new match gets a new file.
- **Settings** opens the Music and Sound effects sliders. Changes take effect immediately and are saved on this device. The main menu shares these settings. Back returns to Pause.
- **Admin** opens [resource grants](./admin-grant-resources.md) and [Tuning](./tuning-panel.md). The host can also open [Map Settings](./map-settings-panel.md) from Admin.
- `menu-leave` Main menu leaves the session and goes back to the main menu.
- `quit-prompt` `Scripts/shell/quit_prompt.gd` shows a centered Style C card over the dimmed world on back or window close. Cancel or Esc dismisses it while the match keeps running. Quit closes the network session before exiting.

## How to get to it (user POV)

- Host, tap the three-bar button, open Settings and adjust Music volume, then go Back and try Resume, Save, Scores and Main menu; press back on Android.

## Driving it with verify-flagoria helpers

Time cost: the four tests add about 1 s to `tools/verify.sh` (~2.2 s alone with `--only=`).

- **Proof.** Headers `-- test_ingame_menu_open_resume`, `-- test_ingame_menu_save`, `-- test_ingame_menu_leave`, `-- test_quit_prompt_on_back` with no `FAIL` after them. The leave test also checks that Music appears after opening Settings, updates the Music bus immediately, survives a settings reload and appears in the next match.
- **Drive (live).** `bin/launch.sh drives/combat_hud.gd` clicks the menu button, checks a touch aim does not start and no swing happens under the panel, captures `menu-open` with the top-level buttons and `pause-settings` with both sliders and Back. It verifies that Back returns focus to Settings, Enter reopens it, and Escape returns to Pause before clicking Resume. `bin/launch.sh drives/chop_trees.gd --seed 49` saves through the panel (see [Chop trees (live drive)](./chop-trees.md)). `combat_hud` takes ~3 s.
- **Quit proof (live).** `bin/launch.sh drives/combat_hud.gd --display` captures `quit-confirmation` and checks that Cancel and Quit fit inside the card and viewport, and the dimmer blocks clicks on the menu button. It dismisses the card with Cancel and Esc, then confirms that Quit closes the network session.

For the two landscape captures, run from the repository root with `VERIFY_WINDOW_SIZE=1920x1080` and `VERIFY_WINDOW_SIZE=2400x1080`:

```sh
VERIFY_WINDOW_SIZE=1920x1080 ./.cursor/skills/verify-flagoria/bin/launch.sh drives/combat_hud.gd --display
VERIFY_WINDOW_SIZE=2400x1080 ./.cursor/skills/verify-flagoria/bin/launch.sh drives/combat_hud.gd --display
```
