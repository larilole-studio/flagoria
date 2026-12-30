# Dedicated join password

Drive: drives/join_port.gd
Source: Scripts/net/dedicated_server.gd
Source: Scripts/net/join_authentication.gd
Source: Scripts/net/join_dial.gd
Source: Scripts/net/join_enet_timeout.gd
Source: Scripts/net/player_sessions.gd
Source: Scripts/shell/MainMenu.gd
Source: flagoria_main.gd

Set `FLAGORIA_SERVER_PASSWORD` before starting a dedicated server. Leave it
unset or empty for open joins. In Join Server, enter the address and the shared
password, then press Join. The field masks the password.

A wrong or missing password returns to Join Server with “Wrong password.”
The address stays filled in so the player can enter the password and try again.

- **Peer test.** `test_dedicated_join_password` covers wrong, missing, and correct passwords over UDP and WebSocket. The server's spawn history contains only the accepted player. `test_dedicated_server_join` covers an open server.
- **Displayed drive.** Select Multiplayer, type a WebSocket address and a wrong password, and capture `masked-password`. Press Join and capture `wrong-password` on return. Enter the correct password and confirm the player and server map appear.
- **Time cost.** About 5–10 s in verify and under 5 s added to the existing Join drive.
