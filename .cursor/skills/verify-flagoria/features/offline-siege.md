# Offline home siege windows

Drive: drives/offline_siege.gd
Source: Scripts/mechanics/conquest/siege_windows.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/mechanics/structures/building_health.gd
Source: Scripts/mechanics/mobs/raid_step.gd
Source: Scripts/ui/production_upgrade_popup.gd

While beside your home castle, open its Interact menu and choose **Open 30 min
siege**. The first hostile attack while the owner is connected also opens a
window. The deadline runs on the world clock and continues after disconnect and
across saves. Later hits leave the deadline unchanged. Capturing or removing
the castle closes the window.

The host refuses damage and capture at a dormant home outside its siege window.
During the window, an attacker can breach the home and take the flag using the
normal five-second capture. Field outposts and conquered enemy homes remain
contestable.

While a kingdom is dormant, mob raids can deal up to 12 combined HP of damage
to its free-form walls and defenses within 12 tiles by Manhattan distance of
its home gate.
Outside a siege window, this minor damage leaves at least 1 HP per wall or
defense. The budget persists through save/reload and resets on rejoin.

## Screens

- `home-siege-declaration` shows the declaration button in the castle tooltip.
- `home-siege-window-open` shows an open window with the remaining minutes.
- `dormant-home-protected` uses a dormant-owner fixture with a closed window
  to show the protection notice near the gate.

## Proof

- **Host.** `test_offline_home_siege` covers damage and capture, field outposts,
  owner declaration, disconnect during a siege, deadline persistence and expiry.
- **Host.** `test_offline_perimeter_raid_budget` covers the combined damage cap,
  persistence, the reconnect reset and the perimeter boundary.
- **Displayed fixture.** Click the real home menu button and check the tooltip
  bounds at four viewport sizes. Use movement input beside the dormant castle.

Time cost is under 1 s for the two headless scenarios and about 10 s for the drive.
