extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const SIDES := [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
const ATTACK := "CanvasLayer1/TouchScreenButton"


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var it := current_scene.get_node(INTERACTION) as Interaction
	var inventory := current_scene.get_node(INVENTORY) as Inventory

	step("approach-rock")
	var cell := await _approach_rock(map)
	if cell == Vector2i.MAX:
		printerr("mine: no walkable rock reached")
		done(false)
		return

	var initial := inventory.count_of(Inventory.STONE)
	step("sword-leaves-rock-intact")
	await _aim_attack(it.cell_center(cell) - hero().global_position)
	if not await _sword_swung() or not map.mineable_rock(cell):
		printerr("mine: expected a sword swing to leave rock %s intact" % cell)
		done(false)
		return

	done(await _mine_rock(map, it, inventory, cell, initial))


func _sword_swung() -> bool:
	if not await wait_until(func() -> bool: return hero().isAttacking, 1.0):
		return false
	return await wait_until(func() -> bool: return not hero().isAttacking, 2.0)


func _mine_rock(
	map: TileMap, it: Interaction, inventory: Inventory, cell: Vector2i, initial: int
) -> bool:
	await toggle_mode()
	var hits: Array[int] = []
	it.chop_hit.connect(
		func(target: Vector2i, hit: int) -> void:
			if target == cell:
				hits.append(hit)
	)
	step("first-mining-hit")
	var offset := it.cell_center(cell) - hero().global_position
	await _aim_attack(offset + offset.normalized() * 2.0)
	if not await wait_until(func() -> bool: return hits.size() >= 1, 4.0):
		printerr("mine: chop did not reach rock at %s" % cell)
		return false
	if hits != [1] or not map.mineable_rock(cell) or inventory.count_of(Inventory.STONE) != initial:
		return false
	await snapshot("rock-hit")

	if (
		not await wait_until(func() -> bool: return hits.size() >= 3, 4.0)
		or hits != [1, 2, 3]
		or not map.mineable_rock(cell)
		or inventory.count_of(Inventory.STONE) != initial
	):
		printerr("mine: the first three hits should leave the rock and balance intact")
		return false
	step("deplete-rock")
	if not await wait_until(func() -> bool: return not it.chopping(), 4.0):
		printerr("mine: finish timed out, hits %s and target %s" % [hits, it.chop_cell])
		return false
	if (
		hits != [1, 2, 3, 4]
		or map.mineable_rock(cell)
		or inventory.count_of(Inventory.STONE) != initial + 1
	):
		printerr(
			(
				"mine: hits %s, rock present %s, stone %d"
				% [hits, map.mineable_rock(cell), inventory.count_of(Inventory.STONE)]
			)
		)
		return false
	await snapshot("rock-depleted")
	return true


func _approach_rock(map: TileMap) -> Vector2i:
	var feet: Node2D = hero().get_node("CollisionShape2D")
	var start := map.local_to_map(map.to_local(feet.global_position))
	var rock := Vector2i.MAX
	var best_route: Array[Vector2i] = []
	for cell in map.get_used_cells(GROUND_DECOR_LAYER):
		if cell.distance_squared_to(start) > 100 or not map.mineable_rock(cell):
			continue
		for offset in SIDES:
			var stand: Vector2i = cell + offset
			if not map.predicted_clear(stand):
				continue
			var route := Walk.route(map, start, stand, get_multiplayer().get_unique_id())
			if not route.is_empty() and (best_route.is_empty() or route.size() < best_route.size()):
				best_route = route
				rock = cell
	for waypoint in best_route:
		if not await Walk.walk(self, map, hero(), waypoint):
			return Vector2i.MAX
	return rock


func _aim_attack(offset: Vector2) -> void:
	var button = current_scene.get_node(ATTACK)
	var origin := root.get_final_transform() * Vector2(button.aim_center())
	var delta := to_window(hero(), hero().to_local(hero().global_position + offset))
	delta -= to_window(hero(), Vector2.ZERO)
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = origin if pressed else origin + delta
		event.pressed = pressed
		Input.parse_input_event(event)
		if pressed:
			await process_frame
			var drag := InputEventScreenDrag.new()
			drag.index = 0
			drag.position = origin + delta
			drag.relative = delta
			Input.parse_input_event(drag)
		await process_frame
