# Kingdom production payout

Drive: drives/production_payout.gd
Also driven by: drives/mine_production.gd
Source: Scripts/mechanics/structures/placement_production.gd
Source: Scripts/mechanics/structures/production_upgrades.gd
Source: Scripts/ui/production_upgrade_popup.gd
Source: Scripts/net/player_sessions.gd
Source: Scripts/net/away_summary.gd
Source: Scripts/saves/world_save.gd
Source: Scripts/saves/world_persistence.gd

Mines and sawmills on cells that count toward their owner's land score pay
directly into the resource bar every cycle. Their popup reads “Auto-deposits
to your bar.”

Producers outside claimed land fill one kingdom stockpile up to 120 wood and
80 stone. Production beyond the cap is discarded and the cycle clock carries
on. Tap an owned producer outside claimed land and within reach to view the
pending amounts and Collect. Returning players on a persistent server collect
the stockpile automatically when their session resumes.

The host routes payouts for active and dormant kingdoms. World checkpoints
preserve both inventory balances and pending stockpiles.

- The mine production drive shows a pending payout and the updated inventory
  after Collect. It runs the existing cycle timer with no extra cycle added.
- The production payout fixture drive uses touch input to open the mine popup
  at 960×540. It captures `outside-territory` with the stockpile and Collect,
  then `inside-territory` with the automatic payout mode. Expected time is
  about 8 seconds.
- `test_production_land_payout`, `test_production_land_payout_two_players`,
  and `test_production_land_payout_dormant_save` check per-cycle payout, the
  connected client's resource bar, and a dormant owner's saved production.
  Expected cost is about 6 seconds across the three headless checks.
- The production sync tests cover the cap, collection and rejoin after an
  eight-hour simulated absence. The mine save test reopens a dormant stockpile.
