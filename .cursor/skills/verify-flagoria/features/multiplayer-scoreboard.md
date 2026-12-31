# Multiplayer scoreboard

Drive: drives/multiplayer_scoreboard.gd
Source: Scripts/ui/scoreboard_panel.gd
Source: Scripts/net/player_sessions.gd
Source: Scripts/net/player_presence.gd
Source: Scripts/shell/ingame_menu.gd

Hold **Scores** in the multiplayer HUD to peek at the scores. Release to hide
the overlay. Double tap to pin it, then tap it to close. Menu → Scores opens the
same view. Movement and combat remain available while the scoreboard is open.

Each online player has an appearance badge, name and current score. The count
shows online players and excludes the dedicated server. The server keeps up to
24 recent departures during its current session. Offline rows show the last
score and the last-seen time in UTC.

## Drive

Time cost: about 30 s. The fixture starts a dedicated server and two named
clients, then uses touch input at 960×540. It checks release, pinning and
dismissal, compares both clients' live scores to the server, moves and attacks
while pinned, and watches the second client go offline.

- `scoreboard-held.png` shows two online players while the button is held.
- `scoreboard-pinned.png` shows the updated scores after the double tap.
- `scoreboard-player-offline.png` shows one online player and one last-seen row.
