# Interact mode

Drive: drives/two_player/input_surface_client.gd
Source: Scripts/mechanics/interact/interaction.gd
Source: Scripts/world/object_removals.gd

Chop on the tool wheel (`Scripts/ui/tool_wheel.gd`, [Tool wheel](./tool-wheel.md)) sets interact mode (`Interaction.Mode` in `Scripts/mechanics/interact/interaction.gd`). Sword and bomb are combat. Chopping, building and their sync are in [Chop trees (live drive)](./chop-trees.md), [Chopping trees and bushes](./chop-trees-and-bushes.md) and [Build placement](./build-placement.md).

## Client actions

Chop swings pick flowers, fell trees and bushes, and strike mineable rocks.
The host resolves the chop and flower sweep from its copy of the requesting
player and publishes object changes. Buildings exposes Plank, Wall, Tower,
Castle, Guard, Barracks, Mine, Sawmill, Ballista and Demolish. Wall has separate
starter and extension confirmations and a tap on an owned wall toggles its gate.
Near an owned barracks, Train submits a job. Near the trader, Exchange asks the
host to validate the current offer, reach and wood balance.

The Buildings radial, Orders radial and Tool Wheel entries are listed in
[Shared radial menu](./radial-menu.md) and [Tool wheel](./tool-wheel.md).

## Paired drive

Run both roles under xvfb. Give them the same absolute, empty scratch directory
in `FLAGORIA_INPUT_SYNC` and the same unused UDP port in `FLAGORIA_INPUT_PORT`.
Start one launch with `FLAGORIA_INPUT_ROLE=host` and one with
`FLAGORIA_INPUT_ROLE=client`, each using
`bin/launch.sh drives/two_player/input_surface_client.gd --display`. The client
waits for the host's ready marker. Inspect both logs and the client screenshots
for trade cost, demolition range and ownership refusals, construction changes, and the visible effects of orders
and equipped tools. Requests and replies in the scratch directory record the
state checkpoints checked on both peers.

## Sub-features

- `interact-mode-toggle` chop sets `INTERACT` and sword sets `COMBAT`, and the tool button shows that icon (`-- test_interact_mode_toggle` in `tests/mechanics/trees/test_interact.gd`).
- `interact-space-swing` the `attack` action (Space) still swings the sword the way the hero faces while interact mode is on (`attack_animation` in `Scripts/player/player.gd`, with no mode check). Mouse and touch aimed sword attacks stay combat-only (`Scripts/player/attack_aim.gd`, #231). Intended (#351).

## How to get to it (user POV)

- Host or join a world, select chop on the tool wheel (key 3), then press Space to swing while still in interact mode.

## Driving it with verify-flagoria helpers

Run `doctor.sh` before launching the paired drive or the local mode toggle test.

- **Run.** `./tools/verify.sh`, or `godot --headless --path . --script res://tests/run_tests.gd -- --only=interact_mode_toggle` for chop and sword.
- **Proof.** Header `-- test_interact_mode_toggle` with no `FAIL` after it. Space in interact mode is documentation-only; combat swings are in [Combat and aiming](./combat-and-aiming.md).

## Gotchas

- A plain tap on the on-screen attack button in interact mode starts a chop, not a sword swing (`-- test_attack_aim_touch_guards`).
