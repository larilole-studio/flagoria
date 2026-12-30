# Ruin campaign

Drive: drives/ruin_campaign.gd
Source: Scripts/mechanics/conquest/ruin_campaign.gd
Source: Scripts/world/ruined_sites.gd
Source: Scripts/ui/scoreboard_panel.gd

The first ruin claim starts a campaign that scores the next three dawns.
A kingdom earns one point at each dawn when it owns both a claimed ruin and a
separate enclosed city. The Scores menu shows the current day, the kingdom's
points and the result after the third dawn. Three points meet the goal.

Campaign state follows the world clock across save and restart. A disconnected
kingdom can still score from its surviving holdings.

- **Headless.** `test_ruin_campaign_three_days` claims a ruin, builds a city,
  advances across the three dawns and restores the campaign between dawns from
  the serialized world data. Time cost is about one second.
- **Display fixture.** `campaign-active` shows the objective and points. The
  `campaign-complete` screen shows the last checkpoint and the final result.
