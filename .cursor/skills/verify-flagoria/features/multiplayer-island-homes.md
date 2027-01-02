# Multiplayer island homes

Drive: drives/map_settings_random.gd
Source: Scripts/world/island_spawn_planner.gd
Source: Scripts/world/start_castle.gd
Source: Scripts/world/world_opening.gd
Source: Scripts/net/player_sessions.gd

A fresh dedicated server plans eight homes by default. Pass `--players=N` to choose another count from 2 through 8. The one-player setting uses the shared opening.

The server reserves castles and their gate fronts before placing ruins. Each player starts and respawns near their home gate. Returning players keep their saved position and slot. Small islands can share homes with at least 16 tiles between anchors. The planner uses distinct components and a 44–540 tile band for the nearby cluster.

- `-- test_island_spawn_matrix` checks repeated plans for seeds 11, 42, and 99 with explicit 2, 4, 6, and 8 seat CLI settings and the default of 8, including distinct components, distances, clear gate fronts, and land footprints.
- `-- test_island_spawn_small_world` checks deterministic coastal fallback spacing.
- `-- test_island_spawn_reload` checks that a two-seat save keeps its capacity, slot order, and castle placements when loaded through server args with an eight-seat override.
- `-- test_dedicated_session_smoke` and `-- test_dedicated_websocket_session_smoke` check castle ownership on the dedicated server and two clients across joins and reconnects. The WebSocket smoke checks that the builder still owns a placed wall after reconnecting.
- `-- test_restart_owner_rebind` checks that recycling a home seat preserves a castle captured by another player.

The drive sets two starting players through Map Settings and captures the resulting spawn. The new world starts with one castle owned by the local player and one unclaimed castle.
