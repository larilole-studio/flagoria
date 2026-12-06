extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const PANEL := "CanvasLayer1/TraderPanel"
const DIRECTIONS := [["ui_left", "ui_right"], ["ui_up", "ui_down"]]


func run() -> void:
	if not await start_game():
		return
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var post := current_scene.get_node("World/Traders") as TraderPost
	var panel := current_scene.get_node(PANEL) as TraderPanel
	var inventory := current_scene.get_node(INVENTORY) as Inventory
	var merchant := post.trader()
	if merchant == null:
		_fail("no trader near the starting area")
		return
	var cell := map.local_to_map(map.to_local(merchant.global_position))

	step("walk to the trader and open the offer in Interact mode")
	var actor := hero() as CharacterBody2D
	if not await _approach(map, cell, actor, merchant):
		_fail("could not reach the trader")
		return
	await toggle_mode()
	await tap_cell(cell)
	var quote := panel.get_node("Body/Exchange/ResourceAmounts") as RichTextLabel
	var feedback := panel.get_node("Body/Feedback") as RichTextLabel
	if (
		not panel.visible
		or panel.quoted != Vector2i(5, 2)
		or " ".join(quote.get_parsed_text().split(" ", false)) != "5 → 2"
	):
		_fail("the default trade offer did not open")
		return
	await snapshot("wood-for-stone-offer")

	step("refuse a trade with no wood")
	await click(PANEL + "/Body/Exchange")
	if (
		" ".join(feedback.get_parsed_text().split(" ", false)) != "Need 5"
		or inventory.count_of(Inventory.WOOD) != 0
		or inventory.count_of(Inventory.STONE) != 0
	):
		_fail("the unaffordable trade changed the balance")
		return
	await snapshot("insufficient-wood")

	step("fund the trade and exchange wood for stone")
	await click(PANEL + "/Body/Header/Close")
	await grant_resources("AddWood")
	await tap_cell(cell)
	await click(PANEL + "/Body/Exchange")
	if (
		not panel.visible
		or " ".join(feedback.get_parsed_text().split(" ", false)) != "Received 2"
		or inventory.count_of(Inventory.WOOD) != 95
		or inventory.count_of(Inventory.STONE) != 2
	):
		_fail("the trade did not spend 5 wood and grant 2 stone")
		return
	await snapshot("trade-complete")
	await click(PANEL + "/Body/Header/Close")
	done(not panel.visible)


func _approach(map: TileMap, target: Vector2i, actor: CharacterBody2D, merchant: Mob) -> bool:
	var feet := actor.get_node("CollisionShape2D") as Node2D
	var start := map.local_to_map(map.to_local(feet.global_position))
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(start - Vector2i(14, 14), Vector2i(29, 29))
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in range(grid.region.position.y, grid.region.end.y):
		for x in range(grid.region.position.x, grid.region.end.x):
			var cell := Vector2i(x, y)
			if (
				cell != start
				and (
					not map.predicted_clear(cell) or not map.structure_placement_at(cell).is_empty()
				)
			):
				grid.set_point_solid(cell)
	var path := grid.get_id_path(start, target)
	if path.is_empty():
		print("trader drive: no path from ", start, " to ", target)
	for cell in path:
		if actor.global_position.distance_to(merchant.global_position) <= 35.0:
			return true
		if not await _walk(map.to_global(map.map_to_local(cell)), actor, feet):
			return false
	return actor.global_position.distance_to(merchant.global_position) <= 35.0


func _walk(target: Vector2, actor: CharacterBody2D, feet: Node2D) -> bool:
	for axis in [0, 1]:
		var actions: Array = DIRECTIONS[axis]
		for frame in 90:
			var offset := target[axis] - feet.global_position[axis]
			var speed := actor.velocity[axis]
			if absf(offset) < 2.0 and absf(speed) < 2.0:
				break
			var braking_distance: float = speed * speed / (2.0 * actor.FRICTION)
			if absf(offset) > maxf(1.0, braking_distance) or offset * speed < 0.0:
				var action: String = actions[int(offset > 0)]
				Input.action_press(action)
				await physics_frame
				Input.action_release(action)
			else:
				await physics_frame
		if absf(target[axis] - feet.global_position[axis]) >= 2.0:
			print("trader drive: walking stopped at ", feet.global_position, " toward ", target)
			return false
	return true
