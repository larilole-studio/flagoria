# Gate passage

Drive: drives/gate_passage.gd
Also driven by: drives/two_player/construction_passage.gd
Source: Scripts/player/player_input.gd
Source: Scripts/mechanics/npcs/soldier.gd

A hero and commanded soldiers can walk through gates owned by their side.
Enemy heroes and mobs stop at the closed gate. Enemy soldiers can strike
the gate when it blocks their approach. The gate keeps wall HP and bomb
damage uses the existing wall damage path.

The visual fixture stages a palisade run. Movement input takes the hero
across it. The Command tool sends a soldier through the same opening.
The mob stops short of the gate, and an enemy soldier stops and spends one
wall HP on its first strike. Screens show each position.

The test_gate_passage_two_players scenario drives a host-owned hero and
an opponent into the same gate in sequence. Both peers see the owner
across and the other hero stopped at the wall.

The [paired construction drive](./build-sync.md) also walks a remote owner through the gate that player built. The headless scenario checks the client position on both peers.
