# Kingdom production stockpile

Drive: drives/mine_production.gd
Source: Scripts/mechanics/structures/placement_production.gd
Source: Scripts/mechanics/structures/production_upgrades.gd
Source: Scripts/ui/production_upgrade_popup.gd
Source: Scripts/net/player_sessions.gd
Source: Scripts/saves/world_save.gd
Source: Scripts/saves/world_persistence.gd

Mines and sawmills fill one kingdom stockpile up to 120 wood and 80 stone,
whether the owner is playing, idle or disconnected. Production beyond the cap
is discarded. The cycle clock carries on. Tap an owned producer within reach
to see both pending amounts and collect them into the inventory. Returning
players on a persistent server collect automatically when their session resumes.

The host owns the pending amounts. Collection and gathering build up the
player's inventory independently of the stockpile. World checkpoints include
pending amounts for active and dormant kingdoms.

- The mine production drive shows a pending payout and the updated inventory
  after Collect. It runs the existing cycle timer with no extra cycle added.
- The production sync tests cover the cap, collection and rejoin after an
  eight-hour simulated absence. The mine save test reopens a dormant stockpile.
