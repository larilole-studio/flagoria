# Trader NPC

Drive: drives/trader.gd
Also driven by: drives/two_player/input_surface_client.gd
Source: Scripts/mechanics/npcs/trader_post.gd
Source: Scripts/ui/trader_panel.gd

The host places one stationary trader on clear connected ground near the starting area. The trader uses the mob scene and replicates to joining players. A tap in reach in Interact mode opens a tooltip anchored to the trader. Host and guest players can exchange five wood for two stone. The host validates each exchange and the tooltip shows the quote, shortage, and receipt with resource icons. Trade stays visible and dimmed when the player is short of wood. The host can tune spawn distance, price and yield under Trader in gameplay tuning.

Run `bin/launch.sh drives/trader.gd --display`. The player walks to the trader's wagon with its red-and-cream striped awning, opens the offer, and sees the disabled Trade button and shortage with empty balances. The player uses the menu's wood grant and trades once. Captures show the wagon near the starting castle at play zoom, the shortage, the funded offer, and the receipt with 95 wood and 2 stone in the HUD.

The gameplay drive verifies balances after pressing the disabled button and after an accepted trade. `WorldTooltipBounds.check` checks both Close and Trade in the shortage, funded offer, and receipt at each display size used for the drive. The [paired drive](./interact-mode.md#paired-drive) verifies the guest's receipt and the debit on both peers. `test_trader_authority` in `tests/mechanics/npcs/test_trader.gd` covers invalid actors, reach, stale prices and harmless contact on the host.
