# Mine walkable rocks

Drive: drives/hand_mine_stone.gd
Source: Scripts/mechanics/interact/interaction.gd
Source: Scripts/mechanics/trees/chop_action.gd
Source: Scripts/player/player_combat.gd
Source: Scripts/world/object_removals.gd
Source: Scripts/mechanics/tuning/tuning.gd
Source: Scripts/world/TileMap.gd

Arm Chop with the tool wheel or press **3**. Tap the attack button while facing
a walkable rock, or drag the button to aim. Each impact throws up dust. Four
hits deplete the rock and give one stone to the player who lands the last hit.
A sword swing leaves the rock intact.

The host times the impacts for one active node per player and sends the approved swing, impacts and depletion to peers. Depleted rocks stay gone across chunk redraws, joins,
and save reloads using the existing `world.object_changes` entry
`{"removed": true}`. A partially mined rock starts fresh after a reload.

- **Player-path drive.** Approach a reachable generated rock on Home Island seed 11 and aim a sword
  swing at it. Arm Chop and aim at the same rock. `rock-hit` shows the first
  impact with the rock present and zero stone. `rock-depleted` shows empty
  ground and one stone in the HUD.
- **Two-peer test.** `test_hand_mine_sync` covers host and joiner awards, contested
  depletion, and out-of-reach requests.
- **Dedicated WebSocket test.** The [cut sync scenario](./cut-sync.md) checks that a rock cannot start while the same player is chopping and can deplete on all peers after recovery.
- **Save test.** `test_object_removals_round_trip` checks new depletion and an
  existing stone removal through chunk redraw and save/load.
