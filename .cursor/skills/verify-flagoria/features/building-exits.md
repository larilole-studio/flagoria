# Building exits

Drive: drives/building_exits.gd
Source: Scripts/player/player_input.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/mechanics/structures/structure.gd
Source: Scripts/mechanics/structures/structure_art.gd
Source: Scripts/world/character_wall_draw.gd

A hero can cross the marked approaches on all four sides of their own
buildings. The approaches rotate with the footprint and follow the current
owner after capture. Nearby terrain and separately placed walls still block
movement. The [starting castle](./start-castle.md) has a solid footprint.

The drive walks each building's approaches. Snapshots show the hero
outside each clear side. The tower drive also stops with the hero's feet
just south of the stone foundation. In `tower-south-foundation.png` the
hero's head and body should be visible in front of the stone.

The tower's hidden collision ring still supplies the four owner approaches.
The upright sprite uses the south edge of its visible stone base for draw
order. Barracks approaches still use the visible gate and wall tiles.
`test_rotated_tower_front_edge` checks the draw layer behind and in front of
a quarter-turned tower, then checks that the layer resets on clear ground.

## Production building joins

Walls touching a mine or sawmill draw a footing between the last wall piece
and the building. At the mine's empty northeast corner the footing angles
back to the boulder. A south gate meets the cart or mill apron. The art only
appears where a wall meets the plot. Clear owner approaches remain open. The headless `test_place_mine` checks the northeast join and its
removal. `drives/building_exits.gd` exercises the clear owner approaches on an explicit Medium map fixture.
