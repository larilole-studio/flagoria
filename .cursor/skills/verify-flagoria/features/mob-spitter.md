# Spitter

Drive: drives/mob_spitter.gd
Source: Scripts/mechanics/mobs/spitter.gd
Source: Scripts/mechanics/mobs/mob_projectiles.gd
Source: Scripts/mechanics/mobs/mob_replication.gd
Source: Scripts/mechanics/mobs/mob_catalog.gd
Source: Scripts/mechanics/mobs/mob_animation_cadence.gd
Source: Scripts/mechanics/mobs/mob_timing.gd
Source: Scripts/mechanics/mobs/mob_spawner.gd
Source: Scripts/mechanics/mobs/mob_spit_projectile.gd
Source: Scripts/mechanics/mobs/spit_timing.gd

The gameplay test checks the projectile defaults of 56 px/s, 88 px maximum travel, and a 0.20 s impact effect.

Spitters replace a small share of grass mobs in opening and ambient rosters.
They wander like other mobs, keep their distance from the nearest living
player, and glow before releasing a slow shot aimed at the player's position
when the wind-up began. Shots can be dodged. A shot uses the spitter's spawn
damage, which defaults to one heart early and half a heart late. Terrain,
walls and solid building tiles stop it.
The host resolves movement, shots, and hits. Peers see the wind-up, flight
and impact. Sword and bomb kills award eight points.

## Screens

- `spitter-wind-up` shows the telegraph.
- `spit-in-flight` shows a projectile before it reaches the hero.
- `spit-hit` shows the hero missing one heart.
- `spit-blocked-by-wall` shows a projectile stopped by a palisade.
- `spitter-defeated` shows the spitter after a bomb hit.

## Proof

- **Gameplay test.** `test_mob_spitter_shots` covers out-of-range behavior,
  the 0.7 s wind-up and 1.1 s cooldown boundaries, damage and a blocked
  shot using the host's real projectiles. Both timings are exposed through
  `MobCatalog.TIMING`.
- **Net.** `test_mob_spitter_late_join` verifies that a joining peer sees
  the nearby spitter wind-up and the projectile already in flight, then sees
  the projectile move and expire. On UDP and WebSocket, each observer
  receives only its nearby pair. Moving one hero into and out of range adds
  and removes the replicas without affecting the other observer. Allow about
  4 seconds for both transport rounds.
- **Drive.** Walk to a naturally spawned spitter, take a hit, drag the
  palisade preview into the line of fire and place it, then defeat the
  spitter with a bomb.
