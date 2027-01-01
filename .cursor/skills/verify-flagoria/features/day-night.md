# Day and night

Drive: drives/day_night.gd
Source: Scripts/mechanics/day_night/day_night.gd
Source: Scripts/ui/status_plate_hud.gd

The host owns a 10 minute clock. The world is tinted through day, dusk, night and dawn. The HUD stays at full brightness. Map Settings has a Day and night switch, on by default. The elapsed time is saved with the world. An older save loads at the start of day with the cycle on. Clients and a late joiner follow the host.

## Sub-features

- `clock-phases` holds and the 15 + 30 + 15 eases. Day `#ffffff`, dusk `#eba684`, night `#808cc8`, dawn `#e8b4c8`, smoothstep into `Color.lerp`. The cycle wraps at 600 seconds. Headless: `test_day_night_phases`.
- `clock-save` the in-game menu writes `clock.elapsed`. Loading that file restores it. A version 1 save with no clock loads at elapsed 0 with `day_night_cycle` on. Headless: `test_day_night_save`.
- `clock-switch` Map Settings shows Day and night, on until turned off. With the switch off the tint stays at day. The `CanvasModulate` is not on the HUD `CanvasLayer`. Headless: `test_day_night_cycle_off`.
- `clock-sync` a joined peer and a late joiner report the host's night phase. The run waits on that state. Headless: `test_day_night_sync`. A separate loopback WebSocket clock test, `test_dedicated_clock_bandwidth`, measures the message rate and compares the displayed tint over an accelerated full cycle.
- `clock-match-age` host match seconds advance on physics ticks. The [dedicated server](./dedicated-server.md) seat clock test covers the match deadline and restart.
- `clock-hud` the status plate shows a 16×16 phase icon after the resource counters and hides it with the cycle off. Headless phase and visibility checks: `test_day_night_hud_icon`.

## How to get to it (user POV)

- Open Worlds, then Map Settings. Day and night is on. Host. The world starts in daytime.
- Turn the switch off in Map Settings before starting a new world. The world stays at daytime.

## Driving it with verify-flagoria helpers

Time cost: the clock and HUD headless tests add about 2 s to `tools/verify.sh`. The sync scenario is about 8 s alone and is part of the netcode stress matrix. The bandwidth check adds about 15 s to headless verification. The live drive is about 30 s with `--display`.

- **Stress.** `python3 tools/stress_netcode.py --only=test_day_night_sync`.
- **Proof.** `test_day_night_phases`, `test_day_night_save`, `test_day_night_cycle_off` and `test_day_night_hud_icon` pass headless. `test_day_night_sync` passes on the stress run.
- **Drive (live).** `bin/launch.sh drives/day_night.gd --seed 11 --display`. The four shots show the same map and a readable gold sun at day, orange horizon at dusk, crescent moon at night and pink horizon at dawn. At night the ground, hero and water stay readable.

## Gotchas

- The cycle is 10 minutes, so the drive seeks the host clock to the middle of each hold instead of waiting for dusk and night.
- Night lights are covered by [Night lights](./night-lights.md). Ambient caps at night are [Night mobs](./night-mobs.md).
