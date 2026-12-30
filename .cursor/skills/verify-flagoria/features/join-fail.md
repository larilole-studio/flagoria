# Joining an unreachable server

Drive: drives/join_fail.gd
Source: flagoria_main.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/shell/MainMenu.gd
Source: Scripts/net/join_dial.gd

Select Multiplayer, enter a server address, and choose Join. The connection screen shows the endpoint and Cancel. Cancel goes back to Join Server with the address still filled in. The client enters the game after the server accepts the connection.

An unanswered UDP address times out after about six seconds, including the automatic redials. A bare domain can take up to about twelve seconds across both transports. The failure screen names the attempted transport or transports and lets the player retry the same endpoint or return to the main menu. If the host quits during a match, the client returns to the main menu.

- **Headless proof.** `test_join_port_button` uses an unanswered loopback UDP endpoint and checks Connecting, the bounded timeout, Retry, and Cancel. `test_join_fail_host_quits` uses `tests/join_fail_probe.gd` to check a host quitting mid-match.
- **Live proof.** `bin/launch.sh drives/join_fail.gd --display` enters an unanswered endpoint through the in-game keyboard, captures `connecting` and `join-failed`, and verifies that Back to Menu opens the root menu.
- **Time cost.** The unanswered endpoint check uses the existing six-second wait. The host-quit probe takes about 6–8 s and the live drive about 10 s.
