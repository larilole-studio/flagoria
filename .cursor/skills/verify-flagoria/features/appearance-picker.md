# Player profile and appearance

Drive: drives/appearance_picker.gd
Source: Scripts/shell/appearance_picker.gd
Source: Scripts/shell/player_profile.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/net/join_dial.gd

Singleplayer, Self-Host, and Join Server share a device-local username, banner
color, and emblem. Edits are saved as they are made and appear in the other
menus after leaving a match or restarting the app. A new profile starts with
the blue banner. A device without a profile imports the host details from
the first opened world with a saved name or customized banner. Later profile
edits also apply when hosting a saved world.

The Appearance button opens the palette, preset emblems, and the custom 7×7
grid. Dedicated joins send the profile with the join request. The server still
resolves color collisions and restores a returning player's world appearance.

Run `bin/launch.sh drives/appearance_picker.gd --display`. The drive edits a
username and a custom banner in Join Server, then starts a new process with the
same user data. Check `self-host-prefilled`, `join-server-prefilled`, and
`singleplayer-prefilled` for the same name and banner. The drive starts a
Singleplayer world and connects to a dedicated server, checking the displayed
name and appearance in both sessions. Allow about 20 seconds for the drive.
