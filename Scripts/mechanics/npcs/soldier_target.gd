class_name SoldierTarget
extends RefCounted
## Nearest hostile unit inside a soldier’s sight radius.


static func pick(soldier: Soldier, mobs: Array, players: Array, sight: float) -> Object:
	return _pick_at(soldier.global_position, soldier.owner_peer, mobs, players, sight)


static func at_point(world: Node, origin: Vector2, owner: int, sight: float) -> Dictionary:
	var spawner := world.get_node_or_null("Mobs") as MobSpawner
	var soldiers := world.get_node_or_null("Soldiers")
	var units := soldiers.get_children() if soldiers != null else []
	if spawner != null:
		units.append_array(spawner.mobs())
	var unit := _pick_at(origin, owner, units, world.get_children(), sight) as Node2D
	var buildings := world.get_node_or_null("BuildingHealth") as BuildingHealth
	var reach := origin.distance_to(unit.global_position) if unit != null else sight
	var building := buildings.nearest_enemy(origin, reach, owner) if buildings != null else {}
	if not building.is_empty():
		return {"building": building, "position": building["position"]}
	return {"unit": unit, "position": unit.global_position} if unit != null else {}


static func _pick_at(
	origin: Vector2, owner: int, mobs: Array, players: Array, sight: float
) -> Object:
	var best: Object = null
	var best_d := sight
	for node in mobs:
		if not node is Mob:
			continue
		var mob := node as Mob
		if mob is Soldier and mob.owner_peer == owner:
			continue
		if mob.state == Mob.State.DYING or mob.is_queued_for_deletion():
			continue
		var d := origin.distance_to(mob.global_position)
		if d <= best_d:
			best_d = d
			best = mob
	for node in players:
		if not node is CharacterBody2D:
			continue
		var player := node as CharacterBody2D
		if str(player.name) == str(owner):
			continue
		if not Mob.is_alive(player):
			continue
		var d := origin.distance_to(player.global_position)
		if d <= best_d:
			best_d = d
			best = player
	return best
