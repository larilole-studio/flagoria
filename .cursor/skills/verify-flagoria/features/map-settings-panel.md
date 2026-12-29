# Map Settings panel

Drive: drives/map_settings_random.gd
Source: Scripts/ui/MapAdminPanel.gd
Source: Scripts/world/MapGenParams.gd
Source: Scripts/world/map_gen.gd
Source: Scripts/world/ruined_kingdom_planner.gd

Open **Map Settings** from **Singleplayer** or **Self-Host** to open the Map Generation panel. In a match, **Menu → Admin → Map Settings** opens the same panel with **Host with these** disabled.

- **Island size** sets island radius, archipelago spacing, archipelago island radius, and half-world extent in tiles. Small uses 80 / 80 / 40 / 512, Medium 140 / 112 / 52 / 768, and Big 200 / 144 / 64 / 1024. Home Island uses Medium’s outer settings and a separate 40-tile home radius. The archipelago fields govern the common presets, including open sea beyond the world extent. The island radius is available to single-island maps when Advanced turns archipelago spacing off.
- **Biome size** sets biome frequency. Small uses 0.006, Medium 0.003, and Big 0.002. The lower frequency makes larger biome regions.
- **Spawn biome** defaults to Any. Oceanic, Temperate, Continental, and Dense archipelago search for clear land in that biome. The starting castle's gate front stays in the chosen biome when the spawn search found it.
- New settings start at Home Island / Medium / Any. See [Home island](./home-island.md) for the starting landmass and crossing. A fresh host starts near wood reachable on foot. If there is none within seven walking steps plus an adjacent chop, generation adds up to three trees. The fallback trees regenerate from the saved or synced map inputs like other plants.
- **Advanced** opens the scrolling raw controls. Tap a header to show or hide its fields. **Seeds** starts open with the five seeds in two columns. **Noise**, **Chunks**, **Terrain**, **Foliage**, and **Game** start closed. **Game** includes the day/night toggle and **Starting players**. Choose 2–8 to reserve one home for each player in a new multiplayer world. The one-player setting uses the shared opening. The headers follow the `@export_group` declarations in MapGenParams.
- The seed and spin fields use the touch number pad. Existing map values populate the raw fields and presets show **Custom** when the values do not match a preset. Advanced starts closed each time the panel opens.
- **Random seeds** rerolls seeds. **Random specs** rerolls the common choices and seeds in the common view, or the raw generation specs and seeds in Advanced. **Defaults** restores new-world inputs. **Back** saves the settings and returns to the picker or, when opened in a match, to Admin. In Self-Host, **Host with these** starts a world with the selected inputs.

## Verification

Keep a PNG that shows the Map Generation panel title.

- Run `VERIFY_WINDOW_SIZE=480x270 bin/launch.sh drives/map_settings_random.gd --display` from the verify-flagoria skill. In the Self-Host picker shot, check that **Host new world**, **Map Settings** and **Back** fit below the saved-world list. Compare the common and Advanced shots for five fully visible action buttons, three complete selectors in the common view, and five visible seed fields in Advanced. The drive collapses **Seeds**, opens and closes **Chunks**, then checks the default expansion on reopen and hosts through **Host with these** for the spawn shot. Set **Starting players** to 2 before hosting and check the two reserved castles. In the host’s **Game** group shot, check that both controls remain visible.
- `-- test_map_settings_group_headers` checks the built panel for exactly one grouped row per editor-visible export. `-- test_map_settings_group_dummy_field` adds a plain integer export in **Terrain** and checks that it appears under the existing header with its initial value.
- `-- test_map_settings_simple_choices` checks the common view, presets, and spawn-biome input. `-- test_map_settings_bottom_buttons_visible` checks the 480×270 layout. `-- test_map_settings_covers_params`, `-- test_map_settings_water_reopen`, `-- test_map_settings_number_pad_touch_tap`, `-- test_map_settings_number_pad_spin_boxes`, and `-- test_random_specs_panel_button` cover the raw controls.
- `-- test_spawn_presets_and_starter_wood` hosts with all island sizes and named biomes, verifies wood for seeds 11, 42, and 99, and verifies a fallback grove on a map without natural wood. See [issue evidence](../../../../docs/evidence/map-settings-664/coverage.md) for the biome render results.
- `-- test_random_specs_playable` covers the raw randomization ranges, and `-- test_random_seed_unchanged_by_specs_contract` covers seed-only randomization.
- `-- test_ruin_planner_disabled` checks that the dormant fresh-world planner makes no map queries by default. `-- test_ruin_planner_seed_matrix` covers ordered proposals, plot and approach clearance, spacing, and chunk-paint independence through the planner API.

During a match, Map Settings edits a draft. Preset buttons leave the clock alone.
Back applies the clock switch through the host and saves the generation draft.
