Drive: drives/tuning_panel.gd
Source: Scripts/shell/MainMenu.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/ui/tuning_panel.gd
Source: Scripts/net/tuning_sync.gd
Source: Scripts/mechanics/building/admin_resource_grants.gd
Source: Scripts/mechanics/tuning/tuning.gd
Source: Scripts/saves/world_save.gd
Source: Scripts/world/map_gen.gd

# Tuning panel (#737)

In a match, open **Menu → Admin → Tuning**. The button is
available to the host and to designated admins. The host is the default admin on a new or older world. The game stores designated signed profiles with the world. Every peer receives the resulting values, and the host accepts edits and resource grants only from admins. Close or Android back returns to Admin.

The panel opens on **Economy → Building costs** and remembers the latest
category until the match ends. Tap a section to expand or collapse its category
list. Pick an Economy, Units and combat, or World and visuals category to show
its settings. Drag the rows to scroll, and tap **−** or **+** to step a value
within its registry bounds. Solo changes apply immediately, and a client panel
updates when the host returns the new value.

Changed values are gold and have an inline **Reset** button.
Every row has a **Copy** button that puts its key, default, and current value
on the system clipboard, for example `building.mine_wood (default 15, current 20)`.
**Reset all** asks for confirmation and restores defaults across every tab.
Save keeps each world's own overrides. New worlds and saves without overrides
use the registry defaults.

The player-path drive checks group expansion and collapse, every category,
compact touch targets, touch drag, the minimum clamp, and the live castle price.
For #994, the display run checks the 12 logical pixel outer margin on all four
edges at 1920×1080, 2400×1080, and 960×540. The header, category column, and row
viewport stay inside that margin, and the Castle wood steppers, Reset, and Copy
fit in the row viewport. The drive drags Building costs until the entire
**Demolish refund share** row is visible and takes a screenshot at each size.

For #738 the drive saves and reloads a world through the menus, checks the
Mine preview at 20 wood, and shows the
changed row, the Reset all confirmation, and the panel after clearing overrides.
It checks that cancel preserves the changes and that confirming also resets a
value on another tab.

For #976, the display drive clicks **Copy** and reads the system clipboard
after loading Mine wood at 20 and again after resetting it to 15. It checks
the exact line on each click. Run `drives/tuning_panel.gd` with `--display` for
the clipboard assertions.

The headless save test `_test_tuning_save_round_trip` writes two distinct files
through the in-game Save path and loads each through MapGen. It checks that
Mine wood returns to 20 in the first world and 30 in the second, while a new
world starts at 15 and the registry defaults stay unchanged. It also checks
sparse saves, missing overrides and invalid values. `_test_tuning_save_legacy`
checks older world saves.

The paired `drives/two_player/tuning_sync_host.gd` and `drives/two_player/tuning_sync_client.gd` drives show the host editing Castle wood and the non-admin seeing that price in the build preview with the admin buttons hidden. The `test_tuning_sync` peer test sends grant and edit requests through the real server boundary and checks rejection before designation and after revocation.
