# Player invites

Drive: drives/player_invites.gd
Source: Scripts/shell/MainMenu.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/shell/player_invite_menu.gd

In Join Server, select **Friends** or enter the host's address. When the invite field appears, enter the username and invite code the host shared. After the first successful join, use the same username on that device without a code.

Open Menu → Players as a host or admin to view named players and pending invites. Enter a username or select a player from the list, choose an expiry, and create an invite. Copy the code to share it with that player. Re-issue an invite to replace the previous code or to move the player's progress to another device. Revoke an unredeemed invite to disable its code.

## Verification

- **Drive.** Selects **Friends** in Join Server and types an invite code, checks the username prompt, then opens a hosted game. Creates a seven-day invite from Menu → Players, copies it, re-issues it, and revokes it. Screenshots are `join-invite`, `issued-invite`, and `revoked-invite`. Expected time cost is about 10 seconds.
- **Headless peers.** The [dedicated server](./dedicated-server.md) feature documents join and restart coverage on UDP and WebSocket.
