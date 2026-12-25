# Early ruins

Drive: drives/early_ruins.gd
Source: flagoria_main.gd
Source: Scripts/world/world_opening.gd
Source: Scripts/world/ruined_kingdom_planner.gd
Source: Scripts/world/start_castle.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/mechanics/structures/structure_saves.gd
Source: Scripts/saves/world_persistence.gd

A new World can contain neutral castles away from the opening spawn and homes. The host chooses their sites from the resolved generation inputs before admitting peers. Seed and terrain determine how many fit. The shells use the upright castle footprint. Restored saves and imported map inputs keep their recorded structures.

Walk to a ruin's gate and stay within capture range for five seconds. Living opposing players can contest the timer. Mobs leave neutral castles unclaimed. The first claim gives the castle normal building ownership and conquest scoring while the starting castle keeps its home role.

## Verification

- **Player path.** `drives/early_ruins.gd` opens a fixed island through Worlds and walks from the starting castle to a neutral ruin. Look for the original team castle in `home-castle`, neutral art in `neutral-ruin`, the gate's progress bar in `claiming-ruin`, and the player's team art in `claimed-ruin`. The two `unclaimed-ruin-map` views show the neutral glyph in fog at opening and minimum zoom. `claimed-ruin-map` shows the owned castle glyph.
- **World origin.** `-- test_early_ruins_world_origin` starts the v1–v3 fixtures, an empty existing world, and imported map inputs. It also checks the dedicated command-line origin distinction.
- **Claim and restore.** `-- test_early_ruins_claimed_save` places a mob and player into the gate scenario, saves the world, and verifies the ruin's ownership, rotation, and separate home identity when rehosting, including the neutral-to-owned map marker transition.
- **Two peers.** `-- test_early_ruins_claim_sync` waits for the joiner to receive neutral geometry. It places the joiner at the gate and checks that both peers receive the same authoritative claim. The castle, citadel, and foundation cases check the joiner’s neutral map marker and the owned marker after claim. The citadel and foundation cases also check the owned marker on a late join.
