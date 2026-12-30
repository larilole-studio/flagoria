# Castle Warp

Drive: drives/castle_travel.gd
Source: Scripts/mechanics/conquest/castle_travel.gd
Source: Scripts/mechanics/conquest/castle_travel_state.gd
Source: Scripts/player/player.gd
Source: Scripts/ui/castle_travel_menu.gd
Source: Scripts/ui/production_upgrade_popup.gd

Open a castle in Interact mode while standing by its gate or inside. Castle
Warp unlocks at Lv 6. The destination also needs Lv 6, a visit on foot and a
full uncontested day under the kingdom's ownership. A siege at either end
closes the route. The menu shows owned castles and the reason a route is closed.

Casting takes 10 seconds. Movement, damage or combat interrupts it. A completed
warp puts the hero at the destination gate and starts a five-minute cooldown.
The hero keeps personal gear. Soldiers follow their orders and travel on land.

- **Two peers.** `test_castle_travel_two_players` checks host validation, movement
  interruption, hero-only arrival, late join and the saved cooldown.
- **Save.** `test_castle_travel_save` checks visits, time held, contest and cooldown.
- **Display fixture.** Compare level and first-visit refusals, a channel, the
  destination gate after arrival, cooldown and an active siege.

The focused headless tests add about two seconds. The display drive takes about
30 seconds, including the uninterrupted channel.
