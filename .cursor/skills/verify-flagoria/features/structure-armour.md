# Castle and Barracks armour

Drive: drives/structure_armour.gd
Source: Scripts/mechanics/structures/building_levels.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/production_upgrades.gd
Source: Scripts/ui/production_upgrade_popup.gd
Source: Scripts/ui/soldier_controls.gd

In Interact mode, tap an owned Castle or Barracks within reach and buy level two. The Castle gains
reinforced battlements and heraldic shields. The Barracks gains a forge and armour
rack in its courtyard. The structure keeps its existing footprint and exits.
The upgraded building can forge one shield heart for 5 wood until the player's
armour is full.

- **Displayed fixture.** Compare both level-one buildings on the left with their
  level-two counterparts on the right in `castle-barracks-levels`. Review the
  level-two forge and shield heart in `barracks-forge`. The drive buys both upgrades
  and forges armour through the anchored buttons, checking the buttons fit.
- **Save.** `test_structure_armour_save` restores the armour art and level on a
  destroyed starting Castle and a rotated neutral Barracks.
- **Two peers.** `test_structure_armour_sync` checks the level requirement, host-side debits,
  the client building replica and armour granted by the host.
