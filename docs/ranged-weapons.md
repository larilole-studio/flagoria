# Ranged weapons

Design for #363. Start with the sling and thrown spear to give players a
choice between quick, light shots and harder hits with more recovery time.
Each gets a separate follow-up issue in the ranged weapons milestone.

## Balance anchors

- [The #362 bow](https://github.com/larilole-studio/flagoria/pull/546) shipped
  as the first host-resolved ranged attack. [#771](https://github.com/larilole-studio/flagoria/pull/771)
  removed it after the tool slot became Bomb. The historical row below uses
  `SPEED`, `RANGE`, `DAMAGE` and `COOLDOWN` in
  `Scripts/mechanics/combat/ranged_shot.gd` at `c1e92eb4^`. The 180 px/s speed
  set collision sample spacing. The host resolved the full segment on
  release and showed a 0.2 s tracer (`LINE_TIME` in the historical
  `Scripts/mechanics/combat/ranged_shots.gd`).
- A tile is 16 world px (`TILE_SIZE` in
  [`Scripts/mechanics/conquest/cities.gd`](../Scripts/mechanics/conquest/cities.gd)).
  Player HP is measured in half-hearts. A full hero has 6 HP and gets 1.0 s
  of invulnerability after a hit or respawn (`max_health` and
  `invulnerable_time` in [`Scripts/player/player_health.gd`](../Scripts/player/player_health.gd)).
- A sword hit deals 1 HP to a player (`SWORD_DAMAGE` in
  [`Scripts/player/player.gd`](../Scripts/player/player.gd)). Its aimed
  preview reaches 30 px (`SWORD_REACH` in
  [`Scripts/player/aim_cone_style.gd`](../Scripts/player/aim_cone_style.gd)).
- The bomb defaults to 160 px of range, 2 HP of blast damage, a 1.5 s
  cooldown and a 1.0 s fuse (the `bomb.*` entries in
  [`Scripts/mechanics/tuning/tuning.gd`](../Scripts/mechanics/tuning/tuning.gd)).
  `FLIGHT_SPEED` is 400 px/s, with travel time clamped to 0.25–0.65 s in
  [`Scripts/mechanics/combat/bomb_shot.gd`](../Scripts/mechanics/combat/bomb_shot.gd).
  At full range the pot takes 0.40 s to land before the fuse starts.

## First set

Range is measured from the attack origin. The new designs use the table
speed for flight and hit timing. Cooldown is the minimum time from one
accepted release to the next. Damage is per direct hit on a vulnerable hero.

| Weapon | Max range (tiles / px) | Speed (tiles/s / px/s) | Damage (HP) | Cooldown (s) | Ammo or cost | Feel |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| Bow (historical baseline) | 7.5 / 120 | 11.25 / 180 (collision sampling) | 1 | 1.0 | None | Precise release with a brief tracer. |
| Sling | 5 / 80 | 10 / 160 | 1 | 1.0 | Unlimited stones | Quick flick with a visible pellet. Best just outside melee reach. |
| Thrown spear | 6 / 96 | 15 / 240 | 2 | 1.5 | Unlimited throws | Committed throw with a long silhouette and a distinct recovery pose. |
| Crossbow | 10 / 160 | 25 / 400 | 2 | 2.0 | Unlimited bolts | Fast, straight shot with a mechanical snap and a long reload. |

The sling uses two-thirds of the bow's reach and its damage and cooldown.
Its speed is two-fifths of the bomb's nominal speed, giving the pellet
0.50 s to cross its full range. The spear uses four-fifths of the bow's
reach and the bomb's damage and cooldown. At three-fifths of the bomb's
nominal speed it crosses its full range in 0.40 s. The crossbow uses the
bomb's range, nominal speed and damage, with twice the bow's cooldown
to pay for the longer reach. All cooldowns meet the hero's default
invulnerability window. The first set uses cooldown as its cost, like
the bomb, so playtesting can focus on spacing, aim and timing.

## Aim and host authority

- Use mouse hold/release and touch drag/release through
  [`Scripts/player/attack_aim.gd`](../Scripts/player/attack_aim.gd). Show a
  local aim line capped at the weapon's range and keep the touch dead-zone
  cancel. Fire at the exact angle while keeping the hero's four sprite
  facings. Space uses the hero's facing when aim is idle.
- Follow [#362](https://github.com/larilole-studio/flagoria/issues/362) and
  the current [`BombThrows.resolve`](../Scripts/mechanics/combat/bomb_throws.gd)
  pattern. The host identifies the shooter from the request sender,
  verifies a living shooter and the equipped weapon, rejects invalid aim
  and active cooldowns, and uses the host's copy of the hero and
  `AttackAim.ORIGIN` to start the shot. The host looks up the equipped stats.
  A ranged release triggers only the shot.
- The host checks the travelled segment each tick. Shots skip the shooter,
  allies and dead actors. The first blocking terrain or eligible actor
  ends the shot. Use the existing aimed-attack terrain check for cover.
  Cover, including walls, takes zero damage. An eligible actor can take
  damage once through the existing health or mob API, subject to its
  invulnerability rules. The bomb retains its separate lob and blast.
- Replicate accepted launches and endpoints for flight, impact and audio
  on both peers. Clients interpolate the visual flight. Normal health
  sync carries host results to both peers and to late joiners.

## Art and sound

Use the [hero sprite layout](hero-sprites.md) and [world art scale](art/structures-final/FINAL_SPEC.md).
Draw held weapons as overlays within the hero's 16×16 frame in each
facing, with the same grip across ready, release and recovery. Use the
existing palette, pixel outlines and nearest-neighbour sampling. Keep
projectiles within a 16×16 frame, the world draw size of
`BombThrows.POT_SIZE` in `Scripts/mechanics/combat/bomb_throws.gd`. The
existing [bow sprite](../art/Sprites/NinjaAdventure/Items/Weapons/Bow/Sprite.png)
is 15×7 px and the [arrow](../art/Sprites/NinjaAdventure/FX/Projectile/Arrow.png)
is 13×5 px. Use their scale for thin directional shots.

| Weapon | Held silhouette and projectile frames | Sound cues |
| --- | --- | --- |
| Bow | Curved limbs and taut string. Rotate a single arrow frame along the aim and show a brief hit spark. | String twang and a light shaft tap. |
| Sling | Cord loop and dark pouch. Alternate lit and shaded pebble frames in flight and show a dust puff on contact. | Cord snap and a dry stone tick. |
| Thrown spear | Long shaft and pale point above the shoulder. Use one tip-first flight frame and a brief impact fleck. | Short whoosh and a low thud. |
| Crossbow | Wide stock and visible reload pose. Use one compact bolt frame and a quick impact spark. | Latch clack, reload click and bolt knock. |

Use generated clips released as CC0 or verified CC0 sounds from sources
such as the bundled asset pack. Follow [the audio guide](audio.md) for
`art/audio/sfx/combat/<name>_NN.wav`, the SFX bus and the mixer check.
Record source and licence in [`art/audio/CREDITS.md`](../art/audio/CREDITS.md).
Play the release and impact cues once per accepted event.

## Weapon building-block fit

The first set uses fixed weapon profiles. Later, the
[weapon roadmap (#12)](https://github.com/larilole-studio/flagoria/issues/12)
can supply those same combat stats from equipped parts.

- [#28](https://github.com/larilole-studio/flagoria/issues/28) defines the
  part model and formulas. Possible ranged slots include bow grip, limbs
  and string, sling pouch and cords, spear shaft and head, and crossbow
  stock, limbs and latch. Keep projectile behaviour tied to weapon family
  and use the table as the balance baseline for built gear.
- [#29](https://github.com/larilole-studio/flagoria/issues/29) defines
  equipping and host-applied damage. The host can resolve a built
  weapon's stats on release and retain them through impact.
- [#30](https://github.com/larilole-studio/flagoria/issues/30) defines the
  bench, [#31](https://github.com/larilole-studio/flagoria/issues/31) the
  alternate dice rules, and [#32](https://github.com/larilole-studio/flagoria/issues/32)
  host-owned world pickups. All three can feed the equip path once ranged
  parts exist.

## Build first

The sling establishes visible travel and cover with the bow's damage and
cadence. The thrown spear exercises a different range, speed and damage
on the same path. Crossbow work can follow two-player playtesting.

### Ranged weapons — add the sling

**Scope.** Add an equippable sling with the fixed profile above, aimed pellet flight, pixel art and CC0 cues.

**Done when.** A solo player fires a visible pellet that expires at 5 tiles in the open and stops at intervening cover. In a two-player match each player lands a sling shot and both peers see the same impact and one 1 HP loss. A release during the 1.0 s cooldown spawns no pellet.

### Ranged weapons — add the thrown spear

**Scope.** Add an equippable thrown spear with its fixed profile, throw and recovery art, and CC0 cues using the sling's shot path.

**Done when.** A solo player sees the spear expire at 6 tiles in the open and stop at intervening cover. In a two-player match each player lands a spear and both peers see the same impact and one 2 HP loss. A release during the 1.5 s cooldown spawns no spear.
