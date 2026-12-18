# Actor contact shadows

Drive: drives/actor_contact_shadows.gd
Source: Scripts/world/contact_shadow.gd

The hero, soldiers, and mobs draw the same soft oval under their feet. The oval
follows the actor, stays at ground depth when a wall raises its sprite, and fades
at night using the day/night clock.

- **Proof.** Headless `test_actor_contact_shadows` checks ground ordering, shared
  texture, movement, clock opacity, and removal. Time cost is under 1 s.
- **Fixture.** `bin/launch.sh drives/actor_contact_shadows.gd --display` hosts a
  fixed world and frames the hero, two soldiers, and three mobs. The three
  screenshots show the same actors in daylight, dusk, and night. Time cost is
  about 15 s.
