## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11
## Seed building supplies, then place and train through player input.

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const BarracksProximity := preload("res://Scripts/mechanics/npcs/barracks_proximity.gd")
const TRAIN_POPUP := "CanvasLayer1/BarracksTrain"
const TRAIN := TRAIN_POPUP + "/Rows/TrainButton"
const ORDER := "CanvasLayer1/SoldierOrderButton"


func host_from_menu() -> void:
	var params: MapGenParams = root.get_node("MapGen").params
	params.set_island_size(MapGenParams.MEDIUM)
	await super.host_from_menu()


func run() -> void:
	if not await start_game():
		return
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	var peer := get_multiplayer().get_unique_id()
	# The barracks consumes all the starting stone, leaving training disabled.
	var price := BuildCosts.price(BuildCosts.BARRACKS)
	inventory.add(Inventory.WOOD, price.x + 20)
	inventory.add(Inventory.STONE, price.y)
	var anchor: Vector2i = await _reachable_site(map, interaction)
	if anchor == Vector2i.MAX:
		printerr("train_soldier: no nearby buildable barracks")
		done(false)
		return

	step("build an owned barracks")
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.BARRACKS)
	var center := root.get_visible_rect().get_center()
	var finger := root.get_final_transform() * (center + Vector2(-60, -64))
	var from := interaction.build.cost_viewport
	var origin := map.local_to_map(map.to_local(interaction.to_world(from)))
	var shift := to_window(map, map.map_to_local(anchor)) - to_window(map, map.map_to_local(origin))
	await BuildDrag.drag_touch(self, finger, finger + shift)
	var placement: Dictionary = map.structure_placement_at(anchor)
	var train: Button = current_scene.get_node(TRAIN)
	if (
		placement.get("name") != "barracks"
		or placement.get("owner") != peer
		or not await wait_until(func() -> bool: return not train.is_visible_in_tree(), 2.0)
	):
		printerr("train_soldier: expected an owned barracks with Train hidden at ", anchor)
		done(false)
		return
	await snapshot("train-hidden-far")

	step("walk up to the gate with too little stone")
	var feet := hero().get_node("CollisionShape2D") as CollisionShape2D
	var start := map.local_to_map(map.to_local(feet.global_position))
	var route := WalkCells.route(map, start, anchor + Vector2i(1, 1), peer)
	if (
		route.is_empty()
		or not await _walk_route(map, route)
		or not await wait_until(train.is_visible_in_tree, 2.0)
	):
		printerr("train_soldier: could not walk to the gate")
		done(false)
		return
	var shortages_ok := await _check_shortage(train, inventory, requests, "stone", "Short 4")
	if not shortages_ok or not await _check_dismissal(map, anchor):
		done(false)
		return
	inventory.spend(Inventory.WOOD, 13)
	shortages_ok = (
		await _check_shortage(train, inventory, requests, "both", "Short 1 + 4") and shortages_ok
	)
	inventory.add(Inventory.STONE, 4)
	shortages_ok = (
		await _check_shortage(train, inventory, requests, "wood", "Short 1") and shortages_ok
	)
	if not shortages_ok:
		done(false)
		return

	await grant_resources()
	var walk_back := _return_route(map, route, placement)
	if walk_back.is_empty():
		printerr("train_soldier: no return waypoint beyond barracks close range")
		done(false)
		return
	done(await _train_and_hold(inventory, requests, train, peer, map, walk_back))


func _check_shortage(
	train: Button, inventory: Inventory, requests: SoldierRequests, label: String, expected: String
) -> bool:
	step("check and tap Train while short of " + label)
	await process_frame
	await process_frame
	await snapshot("train-short-of-" + label)
	var popup: WorldTooltip = current_scene.get_node(TRAIN_POPUP)
	var status: RichTextLabel = popup.get_node("Rows/Status")
	var visible_text := " ".join(status.get_parsed_text().split(" ", false)).strip_edges()
	var visible_ok := (
		train.disabled
		and status.is_visible_in_tree()
		and visible_text == expected
		and Bounds.check(self, popup, 1)
	)
	var before := BuildCosts.balance(inventory)
	await _touch(train)
	if (
		requests.pending_job_count() != 0
		or not requests.soldiers().is_empty()
		or BuildCosts.balance(inventory) != before
	):
		printerr("train_soldier: disabled chip accepted a tap while short of ", label)
		return false
	if not visible_ok:
		printerr("train_soldier: incorrect disabled chip while short of ", label)
		return false
	return true


func _check_dismissal(map: TileMap, anchor: Vector2i) -> bool:
	var popup: WorldTooltip = current_scene.get_node(TRAIN_POPUP)
	var before := hero().global_position
	var outside := (
		root.get_final_transform() * (root.get_visible_rect().get_center() + Vector2(90, 0))
	)
	var gate := to_window(map, map.map_to_local(anchor))
	for mouse in [true, false]:
		var pointer := "click" if mouse else "tap"
		step(pointer + " the map outside Train while staying at the gate")
		await _press_at(outside, mouse)
		if popup.is_visible_in_tree() or not hero().global_position.is_equal_approx(before):
			printerr("train_soldier: outside ", pointer, " did not dismiss Train in place")
			return false
		await snapshot("train-dismissed-" + pointer)
		step(pointer + " the barracks to reopen Train")
		await _press_at(gate, mouse)
		if not popup.is_visible_in_tree() or not hero().global_position.is_equal_approx(before):
			printerr("train_soldier: barracks ", pointer, " did not reopen Train in place")
			return false
		await snapshot("train-reopened-" + pointer)
	return true


func _touch(control: Control) -> void:
	await _press_at(to_window(control, control.size / 2.0), false)


func _press_at(at: Vector2, mouse: bool) -> void:
	for pressed in [true, false]:
		var event: InputEvent
		if mouse:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.global_position = at
		else:
			event = InputEventScreenTouch.new()
		event.position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func _train_and_hold(
	inventory: Inventory,
	requests: SoldierRequests,
	train: Button,
	peer: int,
	map: TileMap,
	walk_back: Array[Vector2i]
) -> bool:
	var before := BuildCosts.balance(inventory)
	var cost := Vector2i(
		Tuning.value(&"soldiers.training_wood"), Tuning.value(&"soldiers.training_stone")
	)
	var popup: WorldTooltip = current_scene.get_node(TRAIN_POPUP)
	if (
		train.disabled
		or train.accessibility_name != "Train, %d wood, %d stone" % [cost.x, cost.y]
		or train.size.y < 32.0
		or not Bounds.check(self, popup, 1)
	):
		printerr("train_soldier: incorrect or disabled Train chip")
		return false
	await snapshot("train-ready")

	step("pay wood and stone and wait for training")
	Tuning.set_value(&"soldiers.cap_per_barracks", 1)
	await _touch(train)
	if not await wait_until(func() -> bool: return requests.pending_job_count() == 1, 2.0):
		printerr("train_soldier: Train did not queue a job")
		return false
	if not await wait_until(
		func() -> bool:
			return train.disabled and train.accessibility_description == "barracks full",
		2.0
	):
		printerr("train_soldier: Train did not show a full barracks with a pending job")
		return false
	if (
		BuildCosts.balance(inventory) != before - cost
		or not requests.soldiers().is_empty()
		or not Bounds.check(self, popup, 1)
	):
		printerr("train_soldier: training charge, pending job, or full chip did not match")
		return false
	await snapshot("training-paid")

	step("walk away while training continues")
	var chip_hidden := func() -> bool: return not train.is_visible_in_tree()
	if not await _walk_route(map, walk_back) or not await wait_until(chip_hidden, 2.0):
		printerr("train_soldier: chip stayed visible after walking away")
		return false
	await snapshot("train-hidden-after-walk")
	if not await wait_until(
		func() -> bool:
			return requests.pending_job_count() == 0 and requests.soldiers().size() == 1,
		15.0
	):
		printerr("train_soldier: timed out waiting for the soldier")
		return false
	var soldier: Soldier = requests.soldiers()[0]
	if soldier.owner_peer != peer or soldier.order != "follow":
		printerr("train_soldier: trained soldier did not follow its owner")
		return false
	return (
		await _check_scores_at_gate(map, walk_back, train, chip_hidden)
		and await _check_order_disc(train, soldier)
	)


func _check_scores_at_gate(
	map: TileMap, walk_back: Array[Vector2i], train: Button, chip_hidden: Callable
) -> bool:
	var gate_route := walk_back.duplicate()
	gate_route.reverse()
	if (
		not await _walk_route(map, gate_route)
		or not await wait_until(train.is_visible_in_tree, 2.0)
	):
		printerr("train_soldier: could not return to the gate for the Scores check")
		return false
	if not await _check_score_layout():
		return false
	if not await _walk_route(map, walk_back) or not await wait_until(chip_hidden, 2.0):
		printerr("train_soldier: chip stayed visible after the Scores check")
		return false
	return true


func _check_score_layout() -> bool:
	var popup := current_scene.get_node(TRAIN_POPUP) as WorldTooltip
	var orders := current_scene.get_node(ORDER) as Button
	var scores := current_scene.get_node("CanvasLayer1/ScoreboardPanel") as Control
	var plate := current_scene.get_node("CanvasLayer1/StatusPlate") as Control
	var rows := MENU_PANEL + "/Panel/Margin/VBox/"
	step("open Scores with Train and Orders visible at the barracks")
	await click(MENU_BUTTON)
	await click(rows + "Scores")
	if not scores.visible or not _controls_clear([popup, orders], plate, scores):
		printerr("train_soldier: a soldier control obscured Scores or the status plate")
		return false
	await snapshot("soldier-controls-scores")

	step("close Scores and return to play")
	await click(MENU_BUTTON)
	await click(rows + "Resume")
	if scores.visible or not _controls_clear([popup, orders], plate, scores):
		printerr("train_soldier: soldier controls did not clear the status plate after Scores")
		return false
	await snapshot("soldier-controls-closed-scores")
	return true


func _controls_clear(controls: Array[Control], plate: Control, scores: Control) -> bool:
	for control in controls:
		var bounds := control.get_global_rect()
		if not control.is_visible_in_tree() or bounds.intersects(plate.get_global_rect()):
			return false
		if scores.visible and bounds.intersects(scores.get_global_rect()):
			return false
	return true


func _check_order_disc(train: Button, soldier: Soldier) -> bool:
	var order: Button = current_scene.get_node(ORDER)
	if (
		not await wait_until(order.is_visible_in_tree, 1.0)
		or order.size != Vector2(32, 32)
		or order.accessibility_name != "Soldier orders"
		or train.is_visible_in_tree()
	):
		printerr("train_soldier: expected a global Orders disc away from the barracks")
		return false
	await snapshot("soldier-following")

	step("explain Move to and dismiss without opening the pause menu")
	var radial: RadialMenu = current_scene.get_node(SoldierOrderRadial.RADIAL_PATH)
	await click(ORDER)
	await _tap_order(radial, "move", 1)
	if not radial.visible or radial.highlighted != 1 or soldier.order != "follow":
		printerr("train_soldier: a single tap did not explain Move to")
		return false
	var before := hero().position
	await hold("ui_right", 8)
	if not hero().position.is_equal_approx(before):
		printerr("train_soldier: movement leaked through the radial")
		return false
	await snapshot("soldier-order-explanation")
	await click(MENU_BUTTON)
	if radial.visible or current_scene.get_node(MENU_PANEL).visible:
		printerr("train_soldier: the dismiss tap reached the pause menu")
		return false

	step("confirm Hold and Follow")
	for next in ["hold", "follow"]:
		await click(ORDER)
		await _tap_order(radial, next)
		if soldier.order != next or radial.visible:
			printerr("train_soldier: confirmed order was not applied: ", next)
			return false
		if next == "hold":
			await snapshot("soldier-holding")

	step("confirm Move to")
	await click(ORDER)
	await _tap_order(radial, "move")
	var mode: SoldierMoveMode = current_scene.get_node(SoldierMoveMode.NODE_NAME)
	await snapshot("move-to-armed")
	return not radial.visible and mode.active and soldier.order == "follow"


func _tap_order(radial: RadialMenu, order: String, taps := 2) -> void:
	var index := SoldierOrderRadial.ORDERS.find(order)
	var at := root.get_final_transform() * radial.option_position(index)
	for i in range(taps):
		for pressed in [true, false]:
			var event := InputEventScreenTouch.new()
			event.index = 1
			event.position = at
			event.pressed = pressed
			Input.parse_input_event(event)
			Input.flush_buffered_events()
	await process_frame


func _return_route(
	map: TileMap, approach: Array[Vector2i], placement: Dictionary
) -> Array[Vector2i]:
	var proximity := BarracksProximity.new()
	var route := approach.duplicate()
	route.reverse()
	for i in range(1, route.size()):
		var center := map.to_global(map.map_to_local(route[i]))
		# Allow for the hero origin above or below the feet and the walker's stop tolerance.
		if proximity.distance(map, placement, center) > BarracksProximity.CLOSE + 8.0:
			return route.slice(0, i + 1)
	return []


func _walk_route(map: TileMap, route: Array[Vector2i]) -> bool:
	for cell in route.slice(1):
		if not await WalkCells.walk(self, map, hero() as CharacterBody2D, cell):
			return false
	return true


func _reachable_site(map: TileMap, interaction: Interaction) -> Vector2i:
	var placer := ConstructionPlacer.new(map)
	for action in ["", "ui_up", "ui_right", "ui_up", "ui_right", "ui_up", "ui_left"]:
		if not action.is_empty():
			await hold(action, 30)
		var origin := map.local_to_map(map.to_local(hero().global_position))
		for dy in [-4, -3, -2, 1, 2, 3]:
			for dx in [0, 3, -3, 4, -4, 1, -1]:
				var cell := origin + Vector2i(dx, dy)
				if (
					interaction.in_reach(cell)
					and placer.can_place_geometry(BuildCosts.BARRACKS, [cell]).is_empty()
					and SoldierRequests.spawn_cell(map, cell, 0) != Vector2.INF
				):
					return cell
	return Vector2i.MAX
