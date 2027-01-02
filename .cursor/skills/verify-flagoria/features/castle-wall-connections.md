# Castle wall connections

Drive: drives/castle_wall_joins.gd
Source: Scripts/mechanics/structures/structure_art.gd

Walls that share an edge or an isolated corner with the castle draw a join
from the wall to the castle sprite in the wall's material. A one-tile gap
leaves the two pieces visually separate.

- **Rendered layer test.** `test_wall_junctions` checks the four sides before
  and after a wall closes a one-tile gap, and after the wall is removed.
  The same test checks the closed castle gate and the tower and barracks collars.
- **Displayed drive.** `bin/launch.sh drives/castle_wall_joins.gd --display`
  places four runs through the Wall tool and captures `castle-west`,
  `castle-north`, `castle-east` and `castle-south`. Check the wooden joins at
  the touching ends and the empty tile at each separated end.
- **Material fixture.** See the castle captures in [Wall and tower junctions](wall-junctions.md).
