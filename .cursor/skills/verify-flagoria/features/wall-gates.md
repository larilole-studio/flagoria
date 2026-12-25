# Player-built wall gates

Drive: drives/wall_gate.gd
Also driven by: drives/two_player/construction_passage.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/structures/structure_saves.gd
Source: Scripts/player/map_zoom.gd
Source: Scripts/player/attack_aim.gd

In interact mode, tap a nearby palisade segment you built to convert it into
a gate. Tap it again to restore the wall. The host verifies reach and wall
ownership. The Wall tool and the default Cut tool both accept the tap.
In normal play, double-click or double-tap the segment to toggle it once.
Clicks on a reachable owned wall are reserved for the gate gesture.
Double-tapping open ground still resets camera zoom.
Walls from earlier saves still load, with no owner assigned.

The drive places a starter block through the Wall tool and a tower to return
to normal play. The screenshots show the plain wall, the gate after a
double-click, the wall restored by a double-tap, and the gate after a second
double-tap. The input test `test_wall_gate_pointer_gestures` checks the
touchscreen gesture in normal play and interact mode.

The two-player city scenario adds a gate to the ring through a client
request and checks the live state and a late joiner's snapshot. The save
round trip checks the gate, its owner, and its remaining wall HP.

The [paired construction drive](./build-sync.md) shows a client placing a wall, converting the center to a gate, and passing through while the host observes the same gate.
