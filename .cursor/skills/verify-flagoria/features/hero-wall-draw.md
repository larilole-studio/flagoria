# Characters in front of walls

Drive: drives/hero_wall_draw.gd
Source: Scripts/world/character_wall_draw.gd
Source: Scripts/mechanics/structures/structure_placer.gd
Source: Scripts/player/player.gd
Source: Scripts/mechanics/mobs/mob.gd
Source: Scripts/mechanics/npcs/soldier.gd

The hero, mobs, and soldiers draw one layer above the top wall cap when their standing body grazes a wall. At two thirds coverage or more, the character returns to z 0 and the wall draws over them. Clear ground also uses z 0, so trees can still cover characters.

The overlap uses each character's standing art relative to its feet or formation origin. The hero uses the 16 px walk body. Mobs use their idle sprite bounds, and lone soldiers, squads, and companies each use their own idle bounds, including the sheet offset. Stone walls, palisades, and open gate lintels count toward coverage. Placed towers sort characters at their visible stone base, as covered by the [building exits drive](./building-exits.md). The elevated castle uses its placed foundation for characters standing south of it. Direct edits to collision under elevated structure art are repainted from the footprint. Clearing placements through the structure API clears the art and collision together.

## How to get to it

Start a world. The hero starts immediately south of the starting castle's closed gate. Look for the hero's full head in front of the stone. When mobs or soldiers approach the near face of a wall, their overlapping bodies should also remain visible.

## Verification

- **Headless test** `test_hero_draws_over_wall_face` checks graze, deep overlap, and clear ground through the live character scenes. It covers the hero, a slime, a lone soldier, a squad, and a company.
- **Headless test** `test_castle_tiles_require_structure_removal` erases the starting gate tile, checks draw order against the placed castle, and verifies that the map restores the gate collision. It also checks that the structure API clears the castle and its collision together.
- **Player drive** `bin/launch.sh drives/hero_wall_draw.gd --seed 49 --display` checks the hero above the starting castle's caps. `01-in-front.png` and `02-in-front-constrained.png` show the hero's head at the default landscape size and 854×480. `03-past-gate.png` shows the hero walking east along the castle front, still above the caps. `04-clear-of-wall.png` shows the hero after walking south, where the drive checks for z 0.
- **Wall occlusion screenshots** Use seed 49 and matching positions on the south face of the starting castle wall. Put the slime two cells west of the gate and the soldier two cells east, their feet 4 px and 5 px south of the wall edge respectively. Compare the visible top of each sprite before and after the fix.
