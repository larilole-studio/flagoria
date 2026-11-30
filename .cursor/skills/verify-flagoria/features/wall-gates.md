# Player-built wall gates

Drive: drives/wall_gate.gd
Source: Scripts/mechanics/walls/wall_builder.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/mechanics/structures/structure_saves.gd

In interact mode, tap a nearby palisade segment you built to convert it into
a gate. Tap it again to restore the wall. The host verifies reach and wall
ownership. The Wall tool and the default Cut tool both accept the tap.
Walls from earlier saves still load, with no owner assigned.

The drive places a starter block through the Wall tool. The screenshots
show the plain wall, the converted gate, and the restored wall.

The two-player city scenario adds a gate to the ring through a client
request and checks the live state and a late joiner's snapshot. The save
round trip checks the gate, its owner, and its remaining wall HP.
