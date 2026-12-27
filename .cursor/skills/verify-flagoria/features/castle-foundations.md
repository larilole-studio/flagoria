# Castle foundations

Drive: drives/castle_foundations.gd
Source: Scripts/world/world_opening.gd
Source: Scripts/world/ruined_sites.gd
Source: Scripts/mechanics/conquest/tower_capture.gd
Source: Scripts/mechanics/conquest/cities.gd
Source: Scripts/mechanics/conquest/land_score.gd
Source: Scripts/mechanics/conquest/flags_held_points.gd
Source: Scripts/mechanics/building/build_costs.gd
Source: Scripts/mechanics/building/foundation_requests.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/structure_saves.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/ui/foundation_finish_popup.gd

Some early ruins start as low castle foundations. Walk to the flag and hold
the approach through the capture timer. Select the claimed foundation to see
the Finish castle action and its price of 40 wood and 30 stone. The action
stays visible when the player is short on resources.

The plot reserves the future castle footprint. Finishing keeps the anchor,
orientation and ownership, and leaves the player's home in place. The host
checks the footprint and charges once when the replacement succeeds. Worlds
save unfinished foundations and finished castles as ordinary placements.

## Verification

- **Player path.** The seeded drive walks from home and uses the foundation
  popup. Review `neutral-foundation`, `claiming-foundation`, `foundation-shortage`,
  `foundation-ready` and `finished-castle`. It also checks the action's
  popup bounds at the four supported viewport sizes. Allow about one minute.
- **Host request and save.** `-- test_castle_foundation_finish` rehosts a saved
  rotated foundation. It checks the reserved plot, occupied footprint,
  insufficient funds, interaction range and the completed placement.
- **Peer replication.** `-- test_castle_foundation_finish_sync` joins at the
  neutral stage, submits two finish requests before the first reply and checks
  the resulting placement with a late joiner. Allow about 15 seconds for both
  headless cases.
