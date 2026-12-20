# City wall team trim

Drive: drives/city_wall_trim.gd
Source: Scripts/mechanics/conquest/cities.gd

Stone city rings use the owner's dark and base cloth shades without an
emblem. The bands follow runs, corners, posts and gates. Capture follows
the new owner. Neutral and creature boundaries keep their original tints.

The seeded display fixture hosts a game and applies the structure and wall rows used
on join for two tower cities with touching barracks. Review the four screenshots in order.

- `join-rows` shows blue on the left and teal on the right.
- `roster-day` changes the left ring to gold without changing either owner.
- `reload-day` restores the saved roster and structures with the same bands.
- `reload-night` shows both rings under the night tint.

Check that both colors meet at the shared edge and stop at the gate leaves.
The masonry and ground casts should stay aligned throughout. The drive
checks the restored owners, abutment overlay and gate tiles. It exercises
join data locally and does not connect a second client.

The headless `test_stone_abutments` checks shared-edge artwork, cleanup on
removal, and owner access through the gate.
