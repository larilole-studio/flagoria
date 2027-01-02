extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const PANEL := "CanvasLayer1/TraderPanel"
const CLOSE := PANEL + "/Body/Actions/Close"
const EXCHANGE := PANEL + "/Body/Actions/Exchange"
const DIRECTIONS := [["ui_left", "ui_right"], ["ui_up", "ui_down"]]
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")


func run() -> void:
	if not await start_game():
		return
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var post := current_scene.get_node("World/Traders") as TraderPost
	var merchant := post.trader()
	if merchant == null:
		_fail("no trader near the starting area")
		return
	var cell := map.local_to_map(map.to_local(merchant.global_position))

	step("walk from the starting castle to its trader with Sword equipped")
	var actor := hero() as CharacterBody2D
	if not await _approach(map, cell, actor, merchant):
		_fail("could not reach the trader")
		return
	var interaction := current_scene.get_node("World/Interaction") as Interaction
	if interaction.mode != Interaction.Mode.COMBAT:
		_fail("the trader drive did not start in Sword mode")
		return
	await snapshot("in-reach-offer-hint")

	step("tap the trader with Sword equipped")
	await tap_cell(cell)
	var hint := merchant.get_node("OfferHint") as RichTextLabel
	if not await _dismiss_and_reopen(cell, hint):
		return
	await _trade(cell)


func _dismiss_and_reopen(cell: Vector2i, hint: RichTextLabel) -> bool:
	var panel := current_scene.get_node(PANEL) as TraderPanel
	var outside := cell + Vector2i(0, 3)
	for method: String in ["click", "tap"]:
		if not panel.visible:
			_fail("the trader offer was not open before the outside %s" % method)
			return false
		step("dismiss the offer with an outside map %s while staying in reach" % method)
		if method == "click":
			await _click_cell(outside)
		else:
			await tap_cell(outside)
		if await wait_until(func() -> bool: return panel.visible or not hint.visible, 0.3):
			_fail("the outside %s did not leave the offer closed with its in-reach hint" % method)
			return false
		await snapshot("offer-dismissed-%s" % method)

		step("reopen the offer with a %s on the trader" % method)
		if method == "click":
			if not await _click_cell(cell):
				_fail("clicking the trader started an attack aim")
				return false
		else:
			await tap_cell(cell)
		if not panel.visible:
			_fail("the %s on the trader did not reopen its offer" % method)
			return false
		await snapshot("offer-reopened-%s" % method)
	return true


func _trade(cell: Vector2i) -> void:
	var panel := current_scene.get_node(PANEL) as TraderPanel
	var exchange := current_scene.get_node(EXCHANGE) as Button
	var quote := panel.get_node("Body/Details/Quote") as RichTextLabel
	var shortage := panel.get_node("Body/Details/Shortage") as RichTextLabel
	var feedback := panel.get_node("Body/Details/Feedback") as RichTextLabel
	var inventory := current_scene.get_node(INVENTORY) as Inventory
	if not panel.visible or _visible_text(quote) != "5 → 2":
		_fail("the default trade offer did not open")
		return

	step("show the wood shortage and keep all actions inside the tooltip")
	if (
		not exchange.disabled
		or not shortage.is_visible_in_tree()
		or _visible_text(shortage) != "Short 5"
		or not Bounds.check(self, panel, 5)
	):
		_fail("the shortage did not leave a visible disabled trade action")
		return
	await click(EXCHANGE)
	if (
		not shortage.is_visible_in_tree()
		or inventory.count_of(Inventory.WOOD) != 0
		or inventory.count_of(Inventory.STONE) != 0
	):
		_fail("the unaffordable trade changed the balance")
		return
	await snapshot("sword-mode-offer")

	step("fund the trade and reopen it with a desktop click in Sword mode")
	await click(CLOSE)
	await grant_resources("AddWood")
	if not await _click_cell(cell):
		_fail("clicking the trader started an attack aim")
		return
	if (
		not panel.visible
		or exchange.disabled
		or shortage.is_visible_in_tree()
		or not Bounds.check(self, panel, 5)
	):
		_fail("the funded offer did not enable trade")
		return
	await snapshot("wood-for-stone-offer")

	step("exchange wood for stone and read the receipt")
	await click(EXCHANGE)
	if (
		not feedback.is_visible_in_tree()
		or _visible_text(feedback) != "+2 received"
		or inventory.count_of(Inventory.WOOD) != 95
		or inventory.count_of(Inventory.STONE) != 2
		or not Bounds.check(self, panel, 5)
	):
		_fail("the trade did not spend 5 wood and grant 2 stone")
		return
	await snapshot("trade-complete")
	await click(CLOSE)
	done(not panel.visible)


func _click_cell(cell: Vector2i) -> bool:
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var at := to_window(map, map.map_to_local(cell))
	var aim := hero().get_node("AttackAim") as AttackAim
	var aimed := false
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		await process_frame
		aimed = aimed or aim.aiming
	return not aimed


static func _visible_text(line: RichTextLabel) -> String:
	return " ".join(line.get_parsed_text().split(" ", false)).strip_edges()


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
