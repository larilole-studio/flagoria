# Structure ground casts through the day/night cycle

Drive: drives/structure_ground_cast_fade.gd
Source: Scripts/mechanics/shadows/ground_shadows.gd

Compare `day`, `dusk`, `night` and `dawn` at one camera position. The
Compact Gatehouse, watchtower and birch keep each silhouette attached to its
foundation or trunk. The shared layer follows the synced clock from 1.0 to
0.25 and back, including inside light pools.

The headless `test_ground_cast_opacity` covers the shared layer, sprite
alignment through rotation, and the cycle-off switch. To capture a host and late joiner at night, launch the
same displayed fixture twice with the same fresh
`STRUCTURE_CAST_PEER_EXCHANGE` directory. Set `STRUCTURE_CAST_PEER_ROLE`
to `host` and `joiner` respectively.
