# Train soldier

Drive: drives/train_soldier.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/ui/soldier_order_radial.gd
Source: Scripts/mechanics/npcs/soldier_stats.gd
Source: Scripts/ui/barracks_train_chip.gd
Source: Scripts/ui/soldier_controls.gd
Source: Scripts/ui/world_tooltip.gd

The training drive selects Medium before hosting to use its seeded barracks site.

## What it does

An owned barracks shows the living hero an anchored Train tooltip within
20 world pixels of the footprint. The tooltip stays pinned until the hero goes
beyond 32 pixels or the barracks is removed. Clicking or tapping the map outside
the tooltip dismisses it in range. Interact with the barracks to reopen it, or
walk out of range and approach again.

The 1, 5 and 10 presets show the total price with resource icons.
A preset stays visible and dimmed when the player is short on resources or the
entire batch cannot fit. The reason shows the missing amounts or remaining
slots. The host checks the preset, training range, ownership, slots and
payment before queuing the full batch. The tooltip can flip below its anchor
to keep an open Scores panel clear.

The Soldiers tuning group defaults to 8 wood, 4 stone, 4 seconds, and 20
soldiers per barracks. Pending jobs and living soldiers count toward the cap.
Accepted jobs continue after the hero leaves. If the host cannot spawn
a soldier, it returns the resources paid for the job. Host saves preserve
the queue, completed soldiers, and tuning overrides. The Orders disc
is available wherever the player has living soldiers. It opens the centered
B2 radial. Tap once to see what an order does and twice to confirm. Follow and
Hold apply to the player's living soldiers. Move to arms a long press on the map. An outside tap dismisses the picker.

## Preconditions

Host a solo match on seed 42. The drive seeds just enough stone to build the
barracks, then uses the Buildings picker, movement, and HUD controls. Grant
resources through the in-game menu after checking all three shortage states and
the state where only the single-soldier preset is affordable.

## Screens

- `train-hidden-far` shows the new barracks before the hero approaches it.
- `train-short-of-stone` and `train-short-of-wood` show the missing amount for the affected resource.
- `train-short-of-both` shows both missing amounts. The Train action is dimmed in all three shortage states.
- `train-dismissed-click` and `train-dismissed-tap` show the hero still at the gate with Train closed.
- `train-reopened-click` and `train-reopened-tap` show Train open again after interacting with the barracks.
- `train-partial-resources` shows 1 enabled and the larger presets dimmed with their shortages.
- `train-ready` and `train-ready-portrait` show all three presets and total prices after granting resources.
- `train-partial-cap` shows the four slots left after queuing the last batch. Only 1 still fits.
- `train-all-presets-spawned` shows the 16 soldiers trained through the three presets.
- `train-hidden-after-walk` shows the hero leaving while training continues.
- `soldier-controls-scores` and `soldier-controls-closed-scores` show Train and
  Orders together at the barracks, with Scores open and then closed.
- `soldier-following` and `soldier-holding` show the Orders disc away from the gate.
- `soldier-order-explanation` shows the Move to explanation on the left.
- `move-to-armed` shows the map targeting tooltip and Cancel button.

## Proof

- **Unit.** `PASS test_soldier_train` in `tests/mechanics/npcs/test_soldier_train.gd`
  covers the tighter range and the 512 px rejection, no charge with a wood, stone, or combined
  shortage, the tuned cap, saving remaining time, and refunding a failed spawn.
- **Net.** `PASS test_soldier_train_two_players` in `tests/net/test_soldier_sync.gd`
  uses `tests/soldier_sync_probe.gd`. The client trains five with one request.
  The host charges the requesting client the saved price for five and the host's
  own balance stays the same. A partially affordable batch, an invalid quantity
  and batches that exceed remaining slots are rejected. The host, client and late
  joiner see the same five soldiers and owner. All five survive destruction of
  their barracks on the host and despawn on every peer after lethal hits.
- **Drive.** `drives/train_soldier.gd` checks tooltip visibility before and after
  walking. It clicks and taps outside Train to dismiss it in place, then
  clicks and taps the barracks to reopen it. It checks all three shortages, taps the disabled single-soldier
  preset and checks availability when only one soldier is affordable.
  `WorldTooltipBounds.check` verifies that all three buttons fit inside both
  the tooltip and viewport in the shortage, funded and capped states. The funded
  layout is checked at 1920×1080, 2400×1080, 960×540 and 1080×1920. The drive taps
  each preset and checks its charge, pending count and completed soldiers.
  It opens and closes Scores with both controls visible and checks their bounds
  against the status plate and open panel. Away from the barracks, it confirms
  Follow, Hold and Move to and checks that the pause button and movement are
  blocked while the order ring is open.
