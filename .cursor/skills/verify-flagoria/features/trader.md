# Trader NPC

Drive: drives/trader.gd
Source: Scripts/mechanics/npcs/trader_post.gd
Source: Scripts/ui/trader_panel.gd

The host places one stationary trader on clear connected ground near the starting area. The trader uses the mob scene and replicates to joining players. A tap in reach in Interact mode opens a compact trade panel. Host and guest players can exchange five wood for two stone. The host validates each exchange and the trader panel shows the result to the requesting player. The host can tune spawn distance, price and yield under Trader in gameplay tuning.

Run `bin/launch.sh drives/trader.gd --display`. The player walks to the trader, opens the offer, and sees a refusal with empty balances. The player uses the menu's wood grant and trades once. Captures show the offer, the refusal, and the receipt with 95 wood and 2 stone in the HUD.

The gameplay drive verifies balances after a refused and accepted trade. `test_trader_authority` in `tests/mechanics/npcs/test_trader.gd` covers invalid actors, reach, stale prices and harmless contact on the host.

The offer, shortage and receipt pair the HUD resource icons with numeric amounts.
