# Player profile and appearance

Drive: drives/appearance_picker.gd
Source: Scripts/shell/appearance_picker.gd
Source: Scripts/shell/player_profile.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/net/join_dial.gd

Singleplayer and Multiplayer share a device-local username, banner
color, and emblem. Edits are saved as they are made and appear in the other
menus after leaving a match or restarting the app. A new profile starts with
the blue banner. A device without a profile imports the host details from
the first opened world with a saved name or customized banner. Later profile
edits also apply when loading a saved world.

The Appearance button opens the palette, preset emblems, and the custom 7×7
grid. Dedicated joins send the profile with the join request. The server still
resolves color collisions and restores a returning player's world appearance.

The headless `test_device_profile_restart` row in `tests/ui/test_device_profile.gd`
loads a legacy world into empty device storage and checks the imported name and
banner. It then edits the profile and restarts the app with the same storage.
The row checks both menus, the loaded Singleplayer world, and an admitted
dedicated client against the edited values. CI logs the row's elapsed time.

Run `bin/launch.sh drives/appearance_picker.gd --display` to review the
`custom-emblem`, `join-server-prefilled`, and `singleplayer-prefilled` captures.
The screenshots show the custom grid and the shared name and banner in both menus.
