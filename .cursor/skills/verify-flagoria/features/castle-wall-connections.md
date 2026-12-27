# Castle wall connections

Drive: drives/castle_wall_joins.gd
Source: Scripts/mechanics/structures/structure_art.gd

Palisades that share an edge with the castle draw a masonry join from the
wall to the castle sprite on any side. A one-tile gap leaves the two pieces
visually separate. Place a wall from the Wall tool and extend it away from
the castle, then bend the run alongside the castle with one tile of clearance.

- **Rendered layer test.** `test_wall_junctions` checks the four sides before
  and after a wall closes a one-tile gap, and after the wall is removed.
  The same test checks the closed castle gate and the tower and barracks collars.
- **Displayed drive.** `bin/launch.sh drives/castle_wall_joins.gd --display`
  places four runs through the Wall tool and captures `castle-west`,
  `castle-north`, `castle-east` and `castle-south`. Check the masonry joins at
  the touching ends and the empty tile at each separated end.
