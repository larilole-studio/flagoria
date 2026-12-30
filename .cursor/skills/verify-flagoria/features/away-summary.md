# Return summary

Drive: drives/away_summary.gd
Source: Scripts/net/away_summary.gd
Source: Scripts/net/player_sessions.gd
Source: Scripts/ui/away_summary_popup.gd

The host shows `While you were away` after a player returns to a persistent
world. It reports the stockpile credited on this join, damage accepted by the
host while the kingdom was offline, and castle, foundation, outpost and city
holdings gained or lost since the previous session. The player can dismiss the
report. First joins have no report.

- **Peer.** The production chains scenario in `test_mine_production_sync.gd`
  verifies a first join, a disconnect, damage to the dormant sawmill and the
  return display alongside the stockpile credit.
- **Save.** `test_return_summary_save` restores damage and the session snapshot
  from serialized world data. It checks gained and lost holdings and first join.
- **Display fixture.** `return-summary` shows a staged report and
  `return-summary-dismissed` shows normal play after pressing Done.

Time cost is under one second for the added save checks and about five seconds
for the display fixture. The existing peer scenario uses one extra damage event.
