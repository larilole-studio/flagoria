# Castle progression and Barracks armour

Drive: drives/structure_armour.gd
Source: Scripts/mechanics/structures/building_levels.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/production_upgrades.gd
Source: Scripts/ui/production_upgrade_popup.gd
Source: Scripts/ui/soldier_controls.gd

In Interact mode, tap an owned Castle or Barracks in reach to buy its next
level. Level two unlocks the forge. It grants one shield heart for 5 wood until
the player's armour is full. The Barracks gains an armour rack at level two.

Castles advance to level 15. Each upgrade raises the price and adds 5 maximum
HP while preserving damage. Levels 1–5 use the Compact Gatehouse. Level 6 adds
a gold-trimmed three-spire keep with a reinforced base. Level 11 adds the
Grand Royal Spire citadel with an armoured gate and grand pennant. Each tier
has blue, red, and neutral art. The footprint and exits stay the same.

- **Displayed fixture.** Compare Castle levels 1, 6, and 11 in `castle-tiers`.
  The drive stages the castles at levels 1, 5, and 10 and buys the tier changes
  through the anchored buttons. `citadel-upgrade` shows the next upgrade
  alongside the forge. `barracks-forge` shows the Barracks shield heart.
- **Save.** `test_structure_armour_save` restores Castle levels and damage
  across both tier thresholds and checks all team variants of the two new
  tiers. It also checks a destroyed starting Castle and a rotated Barracks.
- **Two peers.** `test_structure_armour_sync` buys all 14 Castle upgrades
  from the connected peer and checks replicated levels, HP and debits,
  the level cap, and the Barracks forge.
