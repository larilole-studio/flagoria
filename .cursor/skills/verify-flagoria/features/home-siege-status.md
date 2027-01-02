# Home castle siege status

Drive: drives/home_siege_status.gd
Source: Scripts/mechanics/conquest/siege_windows.gd
Source: Scripts/ui/production_upgrade_popup.gd

Tap a nearby home castle to inspect it. During a siege, the tooltip counts down
in minutes and seconds and tells you the castle can be captured. When offline
protection applies, it shows how much shared perimeter raid damage remains.
Both values update while the tooltip is open.

## Screens

- `home-castle-under-siege` shows the capture countdown on a phone-sized viewport.
- `home-castle-protected` shows the remaining damage after a perimeter raid.

## Proof

- **Displayed fixture.** Tap the castle and check the countdown format and
  progression, the transition to protection, and the full and spent budgets.
  Check the tooltip's castle actions at four viewport sizes.
- **Two peers.** `test_home_siege_status_sync` checks siege and raid snapshots,
  live budget changes, clearing state, and reconnecting.

Time cost is about 10 s for the drive and under 1 s for the local peer test.
