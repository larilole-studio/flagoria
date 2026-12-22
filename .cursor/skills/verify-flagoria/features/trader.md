# Trader NPC

Drive: drives/trader.gd
Also driven by: drives/two_player/input_surface_client.gd
Source: Scripts/mechanics/npcs/trader_post.gd
Source: Scripts/ui/trader_panel.gd

The host places one stationary trader on clear connected ground near the starting area. The trader uses the mob scene and replicates to joining players. Within trade reach, a small icon quote appears above the trader. A tap or click in any interaction mode opens a tooltip anchored to the trader. Clicking or tapping the map outside the offer closes it. The quote remains visible in range, and selecting the trader again reopens the offer. Host and guest players can exchange five wood for two stone. The host validates each exchange and the tooltip shows the quote, shortage, and receipt with resource icons. Trade stays visible and dimmed when the player is short of wood. The host can tune spawn distance, price and yield under Trader in gameplay tuning.

Run `bin/launch.sh drives/trader.gd --display`. The player walks into reach of the merchant wagon with Sword equipped and sees the icon quote above its red-and-cream striped awning. A tap opens the offer with the disabled Trade button and shortage. The drive clicks the map, sees the offer stay closed with the in-reach hint, then clicks the trader to reopen it. It repeats dismissal and reopening with touch and captures both states for each input. The player uses the menu's wood grant, reopens the offer with a desktop click and trades once. Further captures show the funded offer and the receipt with 95 wood and 2 stone in the HUD.

The gameplay drive checks that the desktop click leaves attack aim inactive and verifies balances after pressing the disabled button and after an accepted trade. `WorldTooltipBounds.check` checks both Close and Trade in the shortage, funded offer, and receipt at each display size used for the drive. The [paired drive](./interact-mode.md#paired-drive) verifies the guest's receipt and the debit on both peers. `test_trader_authority` in `tests/mechanics/npcs/test_trader.gd` covers invalid actors, reach, stale prices and harmless contact on the host.

`test_trader_tap_and_hint` checks the hint on both sides of the reach boundary and taps in both interaction modes.
