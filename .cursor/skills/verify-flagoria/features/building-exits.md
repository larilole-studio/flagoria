# Building exits

Drive: drives/building_exits.gd
Source: Scripts/player/player_input.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/structure.gd
Source: Scripts/mechanics/structures/structure_art.gd

A hero can cross the marked approaches on all four sides of their own
buildings. The approaches rotate with the footprint and follow the current
owner after capture. Nearby terrain and separately placed walls still block
movement. The castle keep is solid, so its northern approach runs alongside it.

The drive walks each building's approaches and attempts the castle's west
exit again after placing an adjacent palisade. Snapshots show the hero
outside each clear side and stopped inside the palisade.

## Production building joins

Walls touching a mine or sawmill draw a footing between the last wall piece
and the building. At the mine's empty northeast corner the footing angles
back to the boulder. A south gate meets the cart or mill apron. The art only
appears where a wall meets the plot. Clear owner approaches remain open. The headless `test_place_mine` checks the northeast join and its
removal. `drives/building_exits.gd` exercises the clear owner approaches on an explicit Medium map fixture.
