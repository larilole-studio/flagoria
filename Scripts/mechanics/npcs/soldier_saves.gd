class_name SoldierSaves
extends RefCounted
## Save and restore trained soldiers (#553).


static func capture_world(save: WorldSave, game: Node) -> void:
	save.soldiers = capture(game)
	var requests := game.get_node_or_null("World/Soldiers") as SoldierRequests
	if requests != null and requests.multiplayer.is_server():
		save.soldier_training = requests.capture_training()
		save.soldier_armour_owners = requests.armoured_owners.duplicate()


static func restore_world(save: WorldSave, requests: SoldierRequests) -> int:
	if requests.multiplayer.is_server():
		requests.armoured_owners.assign(save.soldier_armour_owners)
	var restored := restore(save.soldiers, requests)
	requests.restore_training(save.soldier_training)
	return restored


static func capture(game: Node) -> Array:
	var soldiers := game.get_node_or_null("World/Soldiers") as SoldierRequests
	if soldiers == null:
		return []
	var out: Array = []
	for s: Soldier in soldiers.soldiers():
		if s.is_owned_alive(s.owner_peer):
			out.append(
				{
					"name": str(s.name),
					"pos": [s.position.x, s.position.y],
					"owner": s.owner_peer,
					"order": "hold" if s.order in ["move", "attack", "regroup"] else s.order,
					"move_target": [s.move_target.x, s.move_target.y],
					"hp": s.hp,
					"member_hp": SoldierStats.member_hp(s.armoured),
					"barracks_anchor": [s.barracks_anchor.x, s.barracks_anchor.y],
					"members":
					s.member_anchors.map(
						func(anchor: Vector2i) -> Array: return [anchor.x, anchor.y]
					),
					"seed": s.spawn_seed,
				}
			)
			if not s.ruin_site.is_empty():
				out.back()["ruin_site"] = s.ruin_site
	return out


static func restore(rows: Array, soldiers: SoldierRequests) -> int:
	if rows.is_empty() or soldiers == null:
		return 0
	var world := soldiers.get_parent().get_node_or_null("worldMap") as TileMap
	if world == null:
		return 0
	var count := 0
	for row in rows:
		if not row is Dictionary:
			continue
		# Older rows required an existing barracks. New rows retain each
		# recruit even after its training building has been destroyed.
		if not row.has("members") and not _barracks_exists(world, row):
			continue
		var data: Dictionary = row.duplicate()
		if row.has("hp"):
			var old_max := maxi(1, int(row.get("member_hp", 4)))
			var next_max := SoldierStats.member_hp(
				int(row.get("owner", 0)) in soldiers.armoured_owners
			)
			var hp := int(row["hp"])
			var living := clampi(ceili(float(hp) / old_max), 0, Soldier.read_members(row).size())
			data["hp"] = clampi(hp + living * (next_max - old_max), 0, living * next_max)
		if soldiers.spawn_saved(data) != null:
			count += 1
	return count


static func _barracks_exists(world: TileMap, row: Dictionary) -> bool:
	var anchor_arr: Array = row.get("barracks_anchor", [0, 0])
	var anchor := Vector2i(int(anchor_arr[0]), int(anchor_arr[1]))
	var owner := int(row.get("owner", 0))
	for entry in world.placed_structures().values():
		if (
			str(entry.get("name")) == "barracks"
			and int(entry.get("owner")) == owner
			and entry.get("anchor", Vector2i.ZERO) == anchor
		):
			return true
	return false
