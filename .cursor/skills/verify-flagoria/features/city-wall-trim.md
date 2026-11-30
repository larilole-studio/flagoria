# City wall team trim

Drive: drives/city_wall_trim.gd
Source: Scripts/mechanics/conquest/cities.gd

A player's stone city ring shows two shades of team trim. The bands follow
the wall cap and upper front on runs, corners, posts, and gates. Capture
recolors the trim along with the flag. Where barracks and guard-post rings
touch, masonry closes the grass pockets and the trim follows each ring along
the shared edge. Gate art and owner exit flags use the solved walls.

Host to see the blue starting castle. The seeded display drive captures
that ring, changes the fixture to a red owner through the structure sync
API, and captures the same ring again. In both frames the trim reaches the
corners and gate without coloring the ground or gate leaves.

The headless `test_stone_abutments` checks shared-edge artwork, cleanup on
removal, and owner access through the gate.
