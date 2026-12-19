# Flagoria verification map

Maintained recipes for proving user-facing and CI-facing behavior. Read this index only to pick the matching feature file, then open that file and stay on the paths, tests, and `Drive:` it names. Do not treat this index as a reason to open every feature.

## Baseline preconditions

- Working directory is the Flagoria repo root (`project.godot` present).
- Godot is the version in `project.godot` (currently **4.7.x**, check with `$GODOT --version`). `GODOT` points at the editor binary; when it is unset, `doctor.sh`, `drive-verify.sh` and `tools/verify.sh` use `godot` on `PATH`. If doctor reports Godot missing, run `./tools/ensure_godot.sh` once, then doctor again. Never download Godot with ad-hoc shells mid-task.
- Run `./.cursor/skills/verify-flagoria/bin/doctor.sh` and require exit `0`.
- Agent tasks use `brief.template.md` and `python3 tools/agent_budget.py` (`check-brief` / `check-receipt`). PR bodies keep `Verify: once` and `Drive: …` lines.
- Prefer disposable evidence under `.cursor/skills/verify-flagoria/artifacts/`.
- Never drive a long-lived game instance that was not started for this verification run.

## Driving conventions

- Every feature file starts with a `Drive:` line right under its title: `Drive: drives/<name>.gd` when an automated drive covers it, or `Drive: not player-facing` otherwise. Primary drives call `snapshot("<screen>")` for each promised screen. Use `Also driven by:` to name supplemental scripts without changing CI selection.
- Automated proof goes through `tools/verify.sh` via `bin/drive-verify.sh`.
- Visual proof uses `xvfb-run` and `--rendering-driver opengl3` when a display is required.
- Record skips with the unmet precondition; do not report a skipped path as verified through a different path.
- Every feature file, and every new test or drive added to one, states its expected time cost (for example `~5 s in tools/verify.sh`, `~2 min stress`). Time is weighed, not capped: a costly proof is fine when it is worth it. CI's "Job times" summary per workflow run shows the actual figures against recent main runs.

## Proof and skip reporting

- Keep verify logs and screenshots in `artifacts/`; cleanup must not delete them.
- UI proof for Map Settings includes a PNG with the panel title visible.
- Two-peer flows (dedicated server, mobs, health sync, cuts, points) are scripted headless; menu Host/Join has a two-launch drive; the two-GUI play checklist is still manual. See placeholders below.
- After adding or renaming a test or feature file, run `./.cursor/skills/verify-flagoria/bin/check-map.sh` (no Godot, under 1 s). It fails when a feature is missing or duplicated here, a relative Markdown link is broken, a drive is absent from the feature pages, a cited `test_<name>` does not exist, a test is cited by no feature file, or a feature file lacks a `Drive:` line (`Drive: drives/<name>.gd` pointing at an existing drive that calls `snapshot("…")`, or `Drive: not player-facing`). CI enforces the full map check in the required `tools/verify.sh` job only. On a gameplay pull request, `check-map.sh --gameplay --changed-files <paths>` locally also fails when a changed or added feature file lacks that line. Time cost: under 1 s.

## Features

- [Headless verify](./headless-verify.md)
- [Android test build update prompt](./android-update-prompt.md) — offer a newer APK at startup, with offline landscape and portrait evidence.
- [Map characterization](./map-characterization.md)
- [Map Settings panel](./map-settings-panel.md)
- [Two-player Host/Join](./two-player-host-join.md)
- [Player names](./player-names.md) — per-world host names and multiplayer usernames in Scores.
- [Late-join world state](./late-join-state.md)
- [Join failure returns to the main menu](./join-fail.md)
- [Join requires a host address](./join-no-ip.md)
- [Join an address with an optional port](./join-port.md)
- [Dedicated server](./dedicated-server.md)
- [Dedicated cut-and-hit round](./dedicated-play-round.md)
- [Match HUD](./hud-direction-c.md)
- [Player health](./player-health.md)
- [Combat and aiming](./combat-and-aiming.md)
- [Client combat](./client-combat.md) — listen-host sword aim, mob damage, client death and respawn, and per-player inventory retention (#895).
- [Bomb throw](./bomb-throw.md)
- [Tool wheel](./tool-wheel.md)
- [Shared radial menu](./radial-menu.md)
- [Mobs](./mobs.md)
- [Spitter](./mob-spitter.md) — a ranged grass mob, with wind-up and avoidable shots that hit cover.
- [Mob home wandering](./mob-home-wander.md)
- [Trader NPC](./trader.md)
- [Mob band](./mob-band.md)
- [Night mobs](./night-mobs.md)
- [Mob raids](./mob-raid.md)
- [Player spawn](./player-spawn.md) — clear spawn spots and starter trees and mine access on fresh default Home Islands.
- [Characters in front of walls](./hero-wall-draw.md)
- [Tileset and collision](./tileset-and-collision.md)
- [Sky islands](./sky-islands.md)
- [Home island](./home-island.md) — a compact starting island with room to build and water to bridge.
- [Biomes](./biomes.md)
- [Reed Marsh](./reed-marsh.md) — connected swamp shallows, mossy banks and sparse rushes.
- [Day and night](./day-night.md)
- [Actor contact shadows](./actor-contact-shadows.md)
- [Night lights](./night-lights.md)
- [Map save files](./map-save.md)
- [Object removals save](./object-removals-save.md)
- [Player save](./player-save.md)
- [Stone resource](./stone-resource.md)
- [Mine walkable rocks](./hand-mine-stone.md)
- [Map zoom](./map-zoom.md)
- [Chopping trees and bushes](./chop-trees-and-bushes.md)
- [Chop trees (live drive)](./chop-trees.md)
- [Cut sync (two-player)](./cut-sync.md)
- [Regrowth sync messages](./regrow-sync.md)
- [Tree sprouts](./tree-sprouts.md)
- [Generated tree canopies](./tree-canopies.md) — pixel-grid canopy size and generated-tree comparison (#966).
- [Tree ground casts](./tree-ground-casts.md) — shared southeast casts for live trunks and stumps on grass, sand and island edges.
- [Dead player cuts nothing](./dead-player-cut.md)
- [Cut request limit](./cut-rate-limit.md)
- [Explored map](./explored-map.md)
- [Building attack alerts](./building-alert.md)
- [Build costs](./build-costs.md)
- [Stone building costs](./stone-costs.md)
- [Construction placement](./construction-placement.md)
- [Build placement](./build-placement.md)
- [Building exits](./building-exits.md)
- [Build sync](./build-sync.md)
- [Build tower](./build-tower.md)
- [Ballista upgrade](./build-ballista.md)
- [Team cloth badges](./team-cloth-badges.md) — a small ownership marker on production and defense buildings (#959).
- [Upgrade a tower in place](./defense-upgrades.md)
- [Build castle](./build-castle.md) — home defense, soldiers, and expansion.
- [Demolish construction](./demolish-construction.md)
- [Build barracks](./build-barracks.md)
- [Place a mine](./place-mine.md)
- [Place a sawmill](./place-sawmill.md)
- [Production building cap](./producer-cap.md)
- [Produce wood at placed sawmills](./sawmill-production.md)
- [Sawmill animation and sound](./sawmill-animation.md)
- [Produce stone at placed mines](./mine-production.md)
- [Mine cart animation](./mine-cart.md)
- [Train soldier](./train-soldier.md)
- [Long-press Move to](./soldier-move-to.md)
- [Soldier tactical orders](./soldier-tactical-orders.md)
- [Command tool](./command-tool.md)
- [Soldier sight and pursuit](./soldier-sight.md)
- [Soldier formations](./soldier-formations.md)
- [Soldier and Command visuals](./soldier-visuals.md)
- [Soldier fight](./soldier-fight.md)
- [Soldier routes toward mobs](./soldier-mob-path.md)
- [Soldier routes around trees](./soldier-tree-path.md)
- [Soldier routes toward enemy players and structures](./soldier-attack-path.md)
- [Soldier vs peer](./soldier-vs-peer.md)
- [Footprint rotation](./footprint-rotation.md)
- [Free-form walls](./free-form-walls.md)
- [Player-built wall gates](./wall-gates.md)
- [Gate passage](./gate-passage.md)
- [Castle ring exits and gates](./castle-ring.md)
- [Wall health](./wall-health.md)
- [Wood-to-stone wall upgrades](./wall-upgrade.md) — spend four stone on an owned segment to increase its durability (#960).
- [Castle siege](./castle-siege.md)
- [Compact Gatehouse ground casts](./castle-ground-casts.md) — a shared plinth cast with a clear stair approach (#947).
- [Building health](./building-health.md)
- [Wall and tower junctions](./wall-junctions.md)
- [Wall and enclosure ground casts](./wall-ground-cast.md) — four-pixel southeast casts, open approaches and clear courtyards (#944).
- [Stone wall fronts](./stone-wall-fronts.md)
- [Walls and bridges](./walls-and-bridges.md)
- [Plank bridge corners and junctions](./bridge-junctions.md)
- [Bridge joins](./bridge-joins.md)
- [Audio](./audio.md)
- [Main menu](./main-menu.md)
- [Client settings](./settings-client.md)
- [Main menu navigation](./menu-worlds-root.md)
- [Saved servers](./saved-servers.md)
- [Saved worlds](./saved-worlds.md)
- [In-game menu and quit prompt](./ingame-menu.md)
- [Admin resource grants](./admin-grant-resources.md)
- [Asset and animation studio](./asset-studio.md)
- [Portrait asset studio](./studio-phone.md)
- [Save a studio draft to the checkout](./studio-checkout.md)
- [Studio shadow anchors](./studio-shadows.md)
- [Tuning panel](./tuning-panel.md)
- [Multiplayer tuning](./tuning-sync.md)
- [Interact mode](./interact-mode.md)
- [Points](./points.md)
- [Points scoreboard](./points-scoreboard.md)
- [Touch controls](./touch-controls.md)
- [Run control](./run-control.md)
- [Round HUD buttons](./hud-round-buttons.md)
- [Sage HUD discs](./hud-button-styles.md)
- [Customize HUD layout](./hud-customize.md)
- [Gameplay tuning](./gameplay-tuning.md)
- [Structures (data format)](./structures.md)
- [Structure ground casts through the day/night cycle](./structure-ground-cast-fade.md) — fixed-camera phase and late-join captures.
- [Structure placement](./structure-placement.md)
- [Biome overlay](./biome-overlay.md) — F3 shows the biome, tile coordinates and distance to the edge where the world is bounded.
- [Starting castle](./start-castle.md)
- [Castle elevation](./castle-lineup.md)
- [Cities](./cities.md)
- [Tower capture](./tower-capture.md)
- [Defense towers](./defense-towers.md)
- [Bastion and ballista ground casts](./defense-ground-cast.md) — a short southeast cast at each placed defense's feet (#943).
- [Mine and sawmill ground casts](./production-ground-casts.md) — shared cast footprints across plot rotations (#945).
- [Stone Survey defense overlays](./stone-survey-defense.md) — stone range ticks and a silver-tipped bolt (#916).
- [Defend a base against a raid wave](./wave-defense.md) — a displayed host, client and late-join defense check (#896).
- [Flags held points](./flags-held-points.md)
- [Land score](./land-score.md)
- [Conquest sync](./conquest-sync.md)
- [Walls and cities sync](./walls-cities-sync.md)
- [City wall team trim](./city-wall-trim.md)
- [Castle sync](./castle-sync.md)
- [Hero sprites](./hero-sprites.md)
- [App icon](./app-icon.md)

## Placeholders (not verified here yet)

- **#45 automated two-player smoke** — headless movement is `test_dedicated_session_smoke`: a dedicated server and two headless clients, one walking with an input action, the server and the other client seeing the moved position after a rejoin (see Dedicated server and Two-player Host/Join). The required Netcode stress check runs that test. It does not click Host or Join. The two-launch drives `drives/two_player/two_player_host.gd` and `drives/two_player/two_player_client.gd` do click those buttons and are not in CI. Still missing: two GUI humans, a cut the other client sees, and a sword hit the other client sees. The Join-port drive is a separate one-client Join click (see Join an address with an optional port).
- **#48 CLI map renders** — partly covered: `tools/render_biomes.gd` renders a wide biome map (see Biomes), and verify compares the `tools/cli.gd map render --seed 42` text map to `tests/golden/map_render_seed42.txt` (see Headless verify). Still missing: golden image (PNG) diffs.
