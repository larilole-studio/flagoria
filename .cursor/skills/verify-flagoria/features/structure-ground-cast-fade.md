# Structure ground casts through the day/night cycle

Drive: drives/structure_ground_cast_fade.gd
Source: Scripts/mechanics/day_night/day_night.gd
Source: Scripts/mechanics/structures/ground_cast.gd
Source: Scripts/mechanics/trees/tree_casts.gd
Source: Scripts/mechanics/structures/castle_casts.gd
Source: Scripts/mechanics/structures/defense_casts.gd
Source: Scripts/mechanics/structures/production_casts.gd
Source: Scripts/mechanics/walls/wall_casts.gd

Compare `day`, `dusk`, `night` and `dawn` at one camera position. The Compact
Gatehouse, bastion, ballista, mine, sawmill and palisades keep their cast
geometry. Cast opacity follows the synced clock from 1.0 to 0.25 and back,
including inside light pools. Guard post and barracks stone rings are part of
the wall layer. The holds produce no cast redraws.

The headless `test_ground_cast_opacity` covers the structure and tree layers, their ground draw order, and immediate
clock updates, including when the cycle is off or stops. To capture a host and late joiner at night, launch the
same displayed fixture twice with the same fresh
`STRUCTURE_CAST_PEER_EXCHANGE` directory. Set `STRUCTURE_CAST_PEER_ROLE`
to `host` and `joiner` respectively.
