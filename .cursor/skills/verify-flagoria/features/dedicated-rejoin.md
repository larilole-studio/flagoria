# Rejoin a dedicated WebSocket server

Drive: drives/dedicated_rejoin.gd
Source: flagoria_main.gd
Source: Scripts/net/join_dial.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/shell/MainMenu.gd

If a dedicated WebSocket connection closes during a match, choose Rejoin to
return to that server with the same appearance and saved progress. For a
password-protected server, enter the password again in the existing masked
field. Cancel returns to the main menu. Leaving through the in-game menu also
returns to the main menu.

The displayed drive joins through a TCP relay, moves, uses the fixture admin resource grant and builds
a wall. The relay closes the connection while the server keeps running. The
drive captures `disconnected`, then chooses Rejoin and captures `rejoined`
after the server has one live player under a new peer ID and the client has
its wall, balance and appearance. It leaves from the in-game menu, joins a
protected server and repeats the disconnect to capture `rejoin-password`
before canceling. Time cost: about 15–25 seconds for the displayed drive.

The WebSocket round of `test_dedicated_session_smoke` pauses a full-world client’s
network polling, then uses the same profile to reclaim its home while the old
connection still holds the seat. A third player claims the seat after release.
