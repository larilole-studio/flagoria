## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49
## Place the hero and soldier on opposite sides of an isolated solid tree.

const WorldMap := preload("res://Scripts/world/TileMap.gd")


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.set_physics_process(false)
	mobs.clear_mobs()
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var tree_cell := _clear_site(map, origin)
	if tree_cell == Vector2i.MAX:
		printerr("soldier tree path: no clear tree fixture site near the spawn")
		done(false)
		return
	if not map.tree_sprouts().add(tree_cell):
		printerr("soldier tree path: could not place the fixture tree at ", tree_cell)
		done(false)
		return
	var left := _center(map, tree_cell + Vector2i.LEFT * 2)
	var right := _center(map, tree_cell + Vector2i.RIGHT * 2)
	var peer := get_multiplayer().get_unique_id()
	hero().global_position = right
	var soldier := requests.spawn_saved({"owner": peer, "pos": left, "order": "follow", "seed": 11})
	await physics_frame
	if soldier == null or soldier.can_stand_at(_center(map, tree_cell)):
		printerr("soldier tree path: the tree must block the soldier's feet")
		done(false)
		return

	step("follow around the tree")
	var trunk := _center(map, tree_cell)
	var detoured := await wait_until(
		func() -> bool:
			return soldier.position.x >= trunk.x and absf(soldier.position.y - left.y) > 5.0,
		3.0
	)
	if not detoured:
		await snapshot("tree-stall")
		printerr("soldier tree path: follower stalled at ", soldier.position, " with goal ", right)
		done(false)
		return
	await snapshot("tree-detour")
	if not await wait_until(func() -> bool: return soldier.position.distance_to(right) < 21.0, 5.0):
		printerr("soldier tree path: follower did not reach the hero")
		done(false)
		return

	step("command a return around the same tree")
	soldier.global_position = right
	if not requests.host_move(peer, PackedStringArray([str(soldier.name)]), left):
		printerr("soldier tree path: move order was refused")
		done(false)
		return
	var arrived := await wait_until(func() -> bool: return soldier.order == "hold", 6.0)
	await snapshot("tree-move-arrived")
	done(arrived and soldier.position.distance_to(left) < 1.0)


func _center(map: TileMap, cell: Vector2i) -> Vector2:
	return map.to_global(map.map_to_local(cell))


func _clear_site(map: TileMap, origin: Vector2i) -> Vector2i:
	for y in range(-20, 21):
		for x in range(-20, 21):
			var cell := origin + Vector2i(x, y)
			if (
				_clear_route(map, cell)
				and map.tree_sprouts().sprout_tile(cell) != WorldMap.NO_PLANT
			):
				return cell
	return Vector2i.MAX


func _clear_route(map: TileMap, tree_cell: Vector2i) -> bool:
	for y in [-1, 0, 1]:
		for x in range(-2, 3):
			var cell := tree_cell + Vector2i(x, y)
			if not map.predicted_clear(cell) or map.has_wall(cell):
				return false
	return true
