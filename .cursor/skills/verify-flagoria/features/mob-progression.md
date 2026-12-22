# Mob progression

Drive: drives/mob_progression.gd
Source: Scripts/mechanics/mobs/mob_pressure.gd
Source: Scripts/mechanics/mobs/mob_chase.gd
Source: Scripts/mechanics/mobs/mob_opening_plan.gd

Early mobs hit harder and pursue heroes from farther away. Ambient packs start
at up to three mobs per spawn site and taper to single mobs over ten minutes.
Grass packs start at 30% spitters and taper to 3%. Routine slimes and piglets
eventually die to one default tower bolt. Beaches still spawn crabs.

The host samples the Mob progression values in Tuning when each mob spawns.
The curve uses accumulated match time, including with the day/night cycle
switched off. It resumes on load. Mobs keep their spawn stats, and the spawner
and synchronizer deliver state to peers and late joiners.

Walls and gates block mob feet. A chasing mob searches nearby walkable ground
when it cannot move directly, so an adjoining gap can expose the hero. Defense
towers choose the nearest enemy with a clear shot and credit the killing hit
to the owner who fired the bolt. With raids enabled, hits on exposed
defenses use the same spawn damage.

## Proof

- Unit and simulation coverage in `test_mob_pressure` and
  `test_tower_ambient_kill_points` checks the curve, saved age, and scoring for
  two successive ambient waves. Existing mob and tower peer checks cover
  replicated state.
- The displayed fixture walks the hero to a camp using input. It stages the
  packs, walls and tower and sets the match age. The early screenshots show
  reduced health in the open, full health behind the gate, and an attack after
  the pack finds a side opening. The last two show a tower firing and the score
  after three kills.
