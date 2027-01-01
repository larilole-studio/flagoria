# Rejoin a dedicated server

Drive: drives/dedicated_rejoin.gd
Source: flagoria_main.gd
Source: Scripts/net/join_dial.gd
Source: Scripts/ui/map_chart.gd
Source: Scripts/world/world_chunks.gd
Source: Scripts/world/sky_islands.gd
Source: Scripts/net/owned_state.gd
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

The headless `test_dedicated_manual_rejoin` scenario in **Netcode stress** joins
through Multiplayer, saves a wall edit on the dedicated server, and drops the
admitted WebSocket relay. Clicking visible **Rejoin** returns with one live
player under a new peer ID and restores the appearance, wall, and balance.
The protected-server row checks the blank masked prompt and **Cancel**. The
voluntary-leave row checks the main menu after the host removes the player.

The displayed drive joins through the relay and sends app lifecycle
notifications. Review `reconnecting` for the automatic join and `rejoined`
for the restored match. The drive walks on the spawn ground after returning.
On a protected server, review `disconnected` and
`rejoin-password` for manual Rejoin, and `resume-rejected` for the automatic
Multiplayer fallback with a prefilled address and blank password.
Time cost: about 20–35 seconds for the displayed drive.

The WebSocket round of `test_dedicated_session_smoke` pauses a full-world client’s
network polling, then uses the same profile to reclaim its home while the old
connection still holds the seat. A third player claims the seat after release.
Once both reservations expire, the UDP and WebSocket rounds check that the
verified builder gets the same available castle, owner color, and flag on the
running server and after restarting from the expired save. The WebSocket round
also checks that the original wall belongs to the returning builder.
