# Barracks Armour Upgrade

Drive: drives/barracks_armour.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/mechanics/npcs/barracks_proximity.gd
Source: Scripts/mechanics/npcs/soldier_art.gd
Source: Scripts/mechanics/npcs/soldier.gd
Source: Scripts/mechanics/npcs/soldier_saves.gd
Source: Scripts/mechanics/npcs/soldier_stats.gd
Source: Scripts/ui/barracks_train_chip.gd

## What it does

A living owner within training range of an owned level 2 barracks can buy Armour
Upgrade for 60 stone. A level 1 barracks shows the level requirement. The upgrade
belongs to the owner and survives barracks destruction,
save and reload, and multiplayer reconnection. Soldiers start with 6 HP. Armour
raises the maximum to 10 HP per recruit and preserves existing wounds and
casualties. New recruits start with the upgraded maximum. The action shows the
stone price and stays dimmed when unavailable. After purchase it reads
“Armour upgraded” at every owned barracks.

## Screens

The fixture drive stages a barracks on seed 11, then clicks the in-game controls.

- `armour-requires-barracks-level-two` shows the locked upgrade at level 1.
- `unarmoured-recruit` shows the first recruit and the priced upgrade.
- `unarmoured-squad` and `armoured-squad` show the same formation before and after purchase.
- `armoured-recruit` shows a new armoured recruit while the squad guards its post.

## Proof

- **Unit.** `test_soldier_train` checks the base HP of a new soldier.
  `test_barracks_armour_save` covers the level gate, shortage, range, owner scope, a wounded recruit,
  the legacy HP migration, and a new recruit after restoring the serialized save.
- **Net.** `test_soldier_train_two_players` checks that the buyer pays once and
  the host, client and late joiner see the five armoured soldiers and their updated HP.
- **Drive.** Buy Armour Upgrade through the barracks popup and review the soldier
  and squad before and after. Check all four actions fit at the supported viewport sizes.

Time cost is under 1 s for the added unit assertions, with two additional
reliable round trips in the existing peer test and about 20 s for the displayed drive.
