# Train soldier

Drive: drives/train_soldier.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/ui/soldier_order_radial.gd
Source: Scripts/mechanics/npcs/soldier_stats.gd
Source: Scripts/ui/barracks_train_chip.gd
Source: Scripts/ui/soldier_controls.gd

The training drive selects Medium before hosting to use its seeded barracks site.

## What it does

An owned barracks shows the living hero an anchored Train tooltip within
20 world pixels of the footprint. The chip stays pinned until the hero goes
beyond 32 pixels or the barracks is removed. A click or tap on the map outside
the chip dismisses it in range. Click or tap the barracks to reopen it, or
walk out of range and approach again. The host checks training range,
ownership, slots, and payment before queuing the job. The tooltip shows the
price with resource icons. If resources are short, Train stays visible and
dimmed and the tooltip shows the missing amounts. Other disabled states show
a reason line.

The Soldiers tuning group defaults to 8 wood, 4 stone, 4 seconds, and 20
soldiers per barracks. Pending jobs and living soldiers count toward the cap.
An accepted job continues after the hero leaves. If the host cannot spawn
a soldier, it returns the resources paid for the job. Host saves preserve
the queue, completed soldiers, and tuning overrides. The Orders disc
is available wherever the player has living soldiers. It opens the centered
B2 radial. Tap once to see what an order does and twice to confirm. Follow and
Hold apply to the player's living soldiers. Move to arms a long press on the map. An outside tap dismisses the picker.

## Preconditions

Host a solo match on seed 11. The drive seeds just enough stone to build the
barracks, then uses the Buildings picker, movement, and HUD controls. Grant
resources through the in-game menu after checking all three shortage states.
The fixture sets a one-soldier cap before queueing training to show a full barracks.

## Screens

- `train-hidden-far` shows the new barracks before the hero approaches it.
- `train-short-of-stone` and `train-short-of-wood` show the missing amount for the affected resource.
- `train-short-of-both` shows both missing amounts. The Train action is dimmed in all three shortage states.
- `train-dismissed-click` and `train-dismissed-tap` show the hero still at the gate with Train closed.
- `train-reopened-click` and `train-reopened-tap` show Train open again after interacting with the barracks.
- `train-ready` shows the same chip enabled after granting resources.
- `training-paid` shows the two balances and the full-barracks reason after tapping Train.
- `train-hidden-after-walk` shows the hero beyond close range with Train hidden.
- `soldier-controls-scores` and `soldier-controls-closed-scores` show Train and
  Orders together at the barracks, with Scores open and then closed.
- `soldier-following` and `soldier-holding` show the Orders disc away from the gate.
- `soldier-order-explanation` shows the Move to explanation on the left.
- `move-to-armed` shows the map targeting tooltip and Cancel button.

## Proof

- **Unit.** `PASS test_soldier_train` in `tests/mechanics/npcs/test_soldier_train.gd`
  covers the tighter range and the 512 px rejection, no charge with a wood, stone, or combined
  shortage, the tuned cap, saving remaining time, and refunding a failed spawn.
  It advances training explicitly to check that the default job stays pending
  just before four simulation seconds and spawns at exactly four seconds.
- **Net.** `PASS test_soldier_train_two_players` in `tests/net/test_soldier_sync.gd`
  uses `tests/soldier_sync_probe.gd`. The host records both charges against
  the requesting client at the saved price, the client pays both costs, and the
  host's own balance stays the same. The host rejects requests above the cap
  while training is pending and after the soldier spawns. The host, client, and
  late joiner see the same soldier and owner. The soldier survives destruction
  of its barracks on the host and despawns on every peer after a lethal hit.
- **Drive.** `drives/train_soldier.gd` checks tooltip visibility before and after
  walking. It clicks and taps outside Train, checks it stays closed with the
  hero still at the gate, then clicks and taps the barracks to reopen it. It
  checks the missing amounts for all three resource combinations
  and taps each disabled action. `WorldTooltipBounds.check` verifies the actual
  Train button fits inside both the tooltip and viewport in the shortage,
  funded, and full-barracks states. The drive then
  waits for the pending job after tapping Train, checks payment and the
  full-barracks reason, then walks past close range and waits for Train to hide
  and the soldier to spawn. It opens and
  closes Scores with both controls visible and checks their bounds against the
  status plate and open panel. Away from the barracks, it confirms Follow, Hold
  and Move to and checks that the pause button and movement are blocked while
  the order ring is open.
