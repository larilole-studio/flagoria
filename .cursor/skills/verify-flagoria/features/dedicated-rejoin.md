# Rejoin a dedicated server

Drive: drives/dedicated_rejoin.gd
Source: flagoria_main.gd
Source: Scripts/net/join_dial.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/shell/MainMenu.gd

If a multiplayer connection drops while the Android app is in the background,
resuming shows **Reconnecting** and returns to the server with the player's
existing identity. An unreachable server or rejected join opens Multiplayer
with the server address filled in and an error. For a password-protected
server, enter the password again in the existing masked field.

A dedicated WebSocket connection that closes during play still offers
**Rejoin**. **Cancel** returns to the main menu. Leaving through the in-game
menu ends the session and a later resume stays on the main menu.

The displayed drive joins a dedicated WebSocket server through a TCP relay,
moves, uses the fixture admin resource grant and builds a wall. It sends app
lifecycle notifications and drops the relay while the server keeps running.
Review `reconnecting` for the automatic join and `rejoined` for the restored
match. The drive checks that the new peer has the same name, appearance, wall,
balance and position, then quits to menu and checks that resume stays there.
On a protected server it captures `disconnected` and `rejoin-password` for
manual Rejoin, then captures `resume-rejected` for automatic rejoin's
Multiplayer fallback with a prefilled address and blank password.
Time cost: about 20–35 seconds for the displayed drive.

The WebSocket round of `test_dedicated_session_smoke` pauses a full-world client’s
network polling, then uses the same profile to reclaim its home while the old
connection still holds the seat. A third player claims the seat after release.
