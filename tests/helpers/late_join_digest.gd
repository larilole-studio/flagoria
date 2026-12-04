extends RefCounted
## Canonical feature rows for an equality check and readable mismatch reports.


static func capture(main: Node, clock: Node, with_elapsed := false) -> Dictionary:
	var world := main.get_node("World")
	var map: TileMap = world.get_node("worldMap")
	var generated: GeneratedBuildings = world.get_node("GeneratedBuildings")
	var health: BuildingHealth = world.get_node("BuildingHealth")
	var producers := {
		MineProduction.STRUCTURE_NAME: map.mine_production,
		SawmillProduction.STRUCTURE_NAME: map.sawmill_production,
	}
	var rows := {
		"buildings": [],
		"production": [],
		"planks": map.bridges_for_sync(),
		"walls": map.free_wall_cells(true),
		"towers": [],
		"health": [],
		"soldiers": [],
		"flags": world.get_node("TowerCapture").capture_snapshot(),
		"cuts": map.cut_changes(),
		"day/night": [clock.phase(), clock.enabled, clock.synced, clock.spawn_scale()],
		"tuning": Tuning.overrides(),
	}
	for placement: Array in map.structures_for_sync(true):
		var id: int = placement[4]
		rows["buildings"].append(placement.slice(0, 6))
		rows["health"].append(["building", id, health.hp(id), health.max_hp(id)])
		if placement[0] == "tower_wood":
			rows["towers"].append(placement.slice(0, 5))
		var production = producers.get(placement[0])
		if production != null:
			var row := [id, placement[0], production.is_producing(id)]
			if with_elapsed:
				row.append(production.elapsed(id))
			rows["production"].append(row)
	for child in world.get_children():
		if child is CharacterBody2D and str(child.name).is_valid_int():
			var player_health: PlayerHealth = child.health
			rows["health"].append(
				["player", str(child.name), player_health.health, player_health.max_health]
			)
	for cell in generated.occupied_cells():
		rows["buildings"].append([cell, generated.piece_at(cell)])
	for cell: Vector2i in map.auto_structure_cells():
		rows["walls"].append([cell, WallBuilder.atlas_wall_name(map.structure_object_at(cell))])
	for soldier: Soldier in world.get_node("Soldiers").soldiers():
		rows["soldiers"].append(
			[
				str(soldier.name),
				soldier.owner_peer,
				soldier.order,
				soldier.hp,
				soldier.barracks_anchor,
				soldier.member_anchors
			]
		)
	for feature in rows:
		if rows[feature] is Array and feature != "day/night":
			rows[feature].sort_custom(
				func(a: Variant, b: Variant) -> bool: return JSON.stringify(a) < JSON.stringify(b)
			)
	return rows
