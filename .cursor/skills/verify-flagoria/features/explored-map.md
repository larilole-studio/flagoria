# Explored map

Drive: drives/explored_map.gd
Source: Scripts/world/explored_map.gd
Source: Scripts/ui/parchment_map.gd
Source: Scripts/ui/map_chart.gd
Source: Scripts/net/player_sessions.gd
Source: Scripts/world/sky_islands.gd
Source: Scripts/world/world_chunks.gd

Map beside Menu, or M, opens the full parchment sheet directly. The chart reveals cells within 10 cells of the local hero and stores them in 32 × 32 cell chunks. `MapChart` paints newly revealed cells and the shared edges where fresh water touches previously charted land. Each dirty chart chunk uploads once per reveal. World saves keep the explored cells in `player.charted`. On multiplayer rejoin, the server restores the profile’s chart and the client paints the spawn view and its collision before opening the match. The remaining saved cells replay in short slices over subsequent frames, including cells beyond the initial terrain window. Chart textures are built when a map view requests them.

Drag to pan. Use +/−, the wheel, a two-finger pinch, or a trackpad magnify gesture to zoom in whole pixels per cell. Small pinch movements accumulate from the start of the pinch, and the sheet zooms at the current midpoint. The four wood buttons (−, +, recentre and close) sit flush in the sheet's top-right corner, just inside the wood frame. A short dead time after Close ignores Map and Menu so the same lift cannot open the menu. The buttons zoom at the hero, and the wheel and magnify gestures zoom at the pointer. Recentre pans back to the hero while keeping the zoom. Reopening starts at 2 pixels per cell.

Small grey broken towers mark unclaimed ruins, foundations, and citadel keeps through the fog. Once claimed, they use the same team-coloured castle glyph as other castles on explored ground. See [Early ruins](./early-ruins.md) for the claim drive and save and join checks.

The world keeps running while the sheet is open. The local hero cannot move or attack until Close, Esc, M, or a hit dismisses the sheet.

## Verification

- `-- test_explored_map` checks cell coverage and chunk addressing. `-- test_map_chart_incremental_render` compares incremental and full chart pixels across chunk edges, counts texture updates for a reveal and revisit, and checks that neighbouring offshore water does not upload again.
- `-- test_map_chart_rejoin_renders_on_demand` checks that all saved bits survive the rejoin merge, only requested textures are built and later reveals update the painted chart. Time cost: under one second in verify.
- `-- test_parchment_opens_from_hud` checks the playing HUD and opens parchment with a touch on Map. `-- test_parchment_map` checks pan, zoom including slow pinch and magnify gestures, modal controls and dismissal.
- `-- test_rejoin_ground_replay` checks spawn ground, sea collision tiles, movement while a dense 32-chunk chart is still replaying, and saved ground coverage.
- `-- test_dedicated_websocket_session_smoke` checks the same saved cell in the restored chart and in the world tilemap after a WebSocket rejoin. The client walks beyond a cell it explored before leaving. Time cost: a few seconds within the WebSocket smoke.
- `bin/launch.sh drives/explored_map.gd --display --seed 42` checks parchment framing on desktop and phone-sized windows. Expect screenshots of the open sheet, pan, zoom limits, recentre and return to play.
