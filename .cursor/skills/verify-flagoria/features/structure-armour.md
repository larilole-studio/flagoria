# Castle progression and Barracks armour

Drive: drives/structure_armour.gd
Source: Scripts/mechanics/structures/building_levels.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/production_upgrades.gd
Source: Scripts/mechanics/building/castle_progression.gd
Source: Scripts/ui/production_upgrade_popup.gd
Source: Scripts/ui/soldier_controls.gd

[Tap an owned Castle](./defense-popup-taps.md) in reach with Sword or Chop
selected to buy its next level. Tap an owned Barracks in Interact mode. Level
two unlocks the forge. It grants one shield heart for 5 wood until the player's
armour is full. The Barracks gains an armour rack at level two.

Castles advance to level 15. Each upgrade raises the price and adds 5 maximum
HP while preserving damage. Levels 1–5 use the Compact Gatehouse. Level 6 adds
a gold-trimmed three-spire keep with a reinforced base. Level 11 adds the
Grand Royal Spire citadel with an armoured gate and grand pennant. Each tier
has blue, red, and neutral art. The footprint and exits stay the same.

At levels 6 and 11, pick Logistics or Garrison when buying the upgrade.
Each Logistics choice adds one mine slot and one sawmill slot to the kingdom.
Each Garrison choice adds two training slots to owned barracks within 12 cells
of that castle, measured along the grid. A barracks uses the largest nearby
bonus. Previous tier upgrades count as Logistics. The castle menu shows the
choice at purchase and the earned perks afterward.

- **Displayed fixture.** Compare Castle levels 1, 6, and 11 in `castle-tiers`.
  The drive stages the castles at levels 1, 5, and 10 and buys the tier changes
  through the anchored buttons. `citadel-upgrade` shows the next upgrade
  alongside the forge. `barracks-forge` shows the Barracks shield heart.
  `castle-level-6-choice` and `castle-level-11-choice` show both options.
- **Save.** `test_structure_armour_save` restores Castle levels and damage
  across both tier thresholds and checks all team variants of the two new
  tiers. It also checks a destroyed starting Castle and a rotated Barracks.
- **Two peers.** `test_structure_armour_sync` buys all 14 Castle upgrades
  from the connected peer and checks replicated levels, HP and debits,
  the level cap, and the Barracks forge.
