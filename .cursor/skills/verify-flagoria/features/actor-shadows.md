# Actor contact shadows

Drive: drives/actor_shadows.gd
Source: Scripts/player/player.gd
Source: Scripts/mechanics/mobs/mob.gd
Source: Scripts/mechanics/npcs/soldier.gd

The hero, mobs and soldier formations carry one shared contact texture below
their body art. The same day/night opacity used for static casts is applied
through one shared material. Chart visibility and entity removal hide the
contact shadow along with the actor.

The headless `test_actor_shadow` checks ground order, scene ownership, shared
resources, and the opacity values for day, dusk and night. In the fixed-camera
fixture, compare those three captures around the hero, mobs and formations.
The fixture also compares p95 render CPU and draw calls with 40 actor shadows
hidden and visible, with a 0.5 ms p95 budget.
