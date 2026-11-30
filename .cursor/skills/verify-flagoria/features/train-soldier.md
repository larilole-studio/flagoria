# Train soldier

Drive: drives/train_soldier.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/mechanics/npcs/soldier_stats.gd
Source: Scripts/ui/barracks_train_chip.gd

## What it does

An owned barracks shows the living hero a Train chip beside the gate within
20 world pixels of the footprint. The chip stays pinned until the hero goes
beyond 32 pixels or the barracks is removed. The host checks training range,
ownership, slots, and payment before queuing the job. The chip shows both
costs and gives a short reason when training is unavailable.

The Soldiers tuning group defaults to 8 wood, 4 stone, 4 seconds, and 20
soldiers per barracks. Pending jobs and living soldiers count toward the cap.
An accepted job continues after the hero leaves. If the host cannot spawn
a soldier, it returns the resources paid for the job. Host saves preserve
the queue, completed soldiers, and tuning overrides. The Follow/Hold disc
is available wherever the player has living soldiers.

## Preconditions

Host a solo match on seed 11. The drive seeds just enough stone to build the
barracks, then uses the Buildings picker, movement, and HUD controls. Grant
resources through the in-game menu after checking the shortage state.

## Screens

- `train-hidden-far` shows the new barracks before the hero approaches it.
- `train-short-of-stone` shows the disabled chip next to the gate with both costs.
- `train-ready` shows the same chip enabled after granting resources.
- `training-paid` shows the two balances immediately after tapping Train.
- `train-hidden-after-walk` shows the hero leaving while training continues.
- `soldier-following` and `soldier-holding` show the Hold and Follow actions on
  the troop disc away from the gate.

## Proof

- **Unit.** `PASS test_soldier_train` in `tests/mechanics/npcs/test_soldier_train.gd`
  covers the tighter range and the 512 px rejection, no charge when resources
  are short, the tuned cap, saving remaining time, and refunding a failed spawn.
- **Net.** `PASS test_soldier_train_two_players` in `tests/net/test_soldier_sync.gd`
  uses `tests/soldier_sync_probe.gd`. The requesting client pays both resources
  at the host's saved price and the soldier reaches both peers and a late joiner.
- **Drive.** `drives/train_soldier.gd` checks chip visibility before and after
  walking, refuses a tap while short of stone, charges once when tapped nearby,
  and checks the timed spawn and the order disc's action away from the barracks.
