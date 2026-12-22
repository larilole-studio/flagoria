## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42
## Seed building supplies, then place and train through player input.

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const BarracksProximity := preload("res://Scripts/mechanics/npcs/barracks_proximity.gd")
const TRAIN_POPUP := "CanvasLayer1/BarracksTrain"
const TRAIN := TRAIN_POPUP + "/Rows/TrainButton"
const TRAIN_FIVE := TRAIN_POPUP + "/Rows/Train5Button"
const TRAIN_TEN := TRAIN_POPUP + "/Rows/Train10Button"
const PRESET_COSTS := {1: Vector2i(8, 4), 5: Vector2i(40, 20), 10: Vector2i(80, 40)}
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
		or train.is_visible_in_tree()
	):
		printerr("train_soldier: expected an owned barracks with Train hidden at ", anchor)
		done(false)
		return
	await snapshot("train-hidden-far")

	step("walk up to the gate with too little stone")
	var player := hero() as CharacterBody2D
	var start := map.local_to_map(map.to_local(player.global_position))
	var route := WalkCells.route(map, start, anchor + Vector2i(1, 1), peer)
	if (
		route.is_empty()
		or not await WalkCells.walk(self, map, player, start)
		or not await _walk_route(map, route)
	):
		printerr("train_soldier: could not walk to the gate")
		done(false)
		return
	var shortages_ok := await _check_shortage(train, inventory, requests, "stone", "Short 4")
	inventory.spend(Inventory.WOOD, 13)
	shortages_ok = (
		await _check_shortage(train, inventory, requests, "both", "Short 1 + 4") and shortages_ok
	)
	inventory.add(Inventory.STONE, 4)
	shortages_ok = (
		await _check_shortage(train, inventory, requests, "wood", "Short 1") and shortages_ok
	)
	if not shortages_ok or not await _check_dismissal(map, anchor):
		done(false)
		return

	step("check that only a single soldier is affordable")
	BuildCosts.credit(inventory, Vector2i(9, 4))
	await process_frame
	await process_frame
	if (
		train.disabled
		or not _train_button(5).disabled
		or not _train_button(10).disabled
		or _preset_status(5) != "Short 24 + 12"
		or _preset_status(10) != "Short 64 + 32"
	):
		printerr("train_soldier: incorrect partial affordability")
		done(false)
		return
	await snapshot("train-partial-resources")

	await grant_resources()
	route.reverse()
	done(await _train_and_hold(inventory, requests, train, peer, map, route))


func _check_shortage(
	train: Button, inventory: Inventory, requests: SoldierRequests, label: String, expected: String
) -> bool:
	step("check and tap Train while short of " + label)
	await process_frame
	await process_frame
	await snapshot("train-short-of-" + label)
	var popup: WorldTooltip = current_scene.get_node(TRAIN_POPUP)
	var status: RichTextLabel = popup.get_node("Rows/Status")
	var visible_text := _preset_status(1)
	var visible_ok := (
		train.disabled
		and status.is_visible_in_tree()
		and visible_text == expected
		and Bounds.check(self, popup, 3)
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
	var seconds := Tuning.value(&"soldiers.train_seconds")
	var popup: WorldTooltip = current_scene.get_node(TRAIN_POPUP)
	if not await _check_preset_layout(popup):
		return false
	for quantity: int in PRESET_COSTS:
		var button := _train_button(quantity)
		var cost: Vector2i = PRESET_COSTS[quantity]
		if (
			button.disabled
			or (
				button.accessibility_name
				!= "Train %d, %d wood, %d stone" % [quantity, cost.x, cost.y]
			)
			or button.size.y < 32.0
		):
			printerr("train_soldier: incorrect or disabled preset ", quantity)
			return false
	await snapshot("train-ready")

	var expected := 0
	var chip_hidden := func() -> bool: return not train.is_visible_in_tree()
	for quantity: int in PRESET_COSTS:
		step("train %d via its preset" % quantity)
		var before := BuildCosts.balance(inventory)
		var started := Time.get_ticks_msec()
		await _touch(_train_button(quantity))
		if (
			BuildCosts.balance(inventory) != before - Vector2i(PRESET_COSTS[quantity])
			or requests.pending_job_count() != quantity
			or _soldier_count(requests) != expected
		):
			printerr("train_soldier: charge or pending jobs did not match preset ", quantity)
			return false
		if quantity == 10 and not await _walk_away_at_cap(popup, map, walk_back, chip_hidden):
			return false
		expected += quantity
		var spawned := await wait_until(
			func() -> bool: return _soldier_count(requests) == expected, seconds + 5.0
		)
		var elapsed := (Time.get_ticks_msec() - started) / 1000.0
		if not spawned or elapsed < seconds - 0.15:
			printerr(
				(
					"train_soldier: expected %d soldiers after %.1f s, got %d after %.1f s"
					% [expected, seconds, _soldier_count(requests), elapsed]
				)
			)
			return false

	var owned_followers := func(soldier: Soldier) -> bool:
		return soldier.owner_peer == peer and soldier.order == "follow"
	await snapshot("train-all-presets-spawned")
	return (
		requests.soldiers().all(owned_followers)
		and await _check_scores_at_gate(map, peer, walk_back.front(), chip_hidden)
		and await _check_order_disc(train, requests.soldiers()[0])
	)


func _soldier_count(requests: SoldierRequests) -> int:
	var count := 0
	for soldier in requests.soldiers():
		count += soldier.member_count()
	return count


func _walk_away_at_cap(
	popup: WorldTooltip, map: TileMap, walk_back: Array[Vector2i], chip_hidden: Callable
) -> bool:
	if (
		_train_button(1).disabled
		or not _train_button(5).disabled
		or not _train_button(10).disabled
		or _preset_status(5) != "4 slots left"
		or _preset_status(10) != "4 slots left"
		or not Bounds.check(self, popup, 3)
	):
		printerr("train_soldier: preset availability did not reflect the four open slots")
		return false
	await snapshot("train-partial-cap")
	step("walk away while the ten soldiers are training")
	if not await _walk_route(map, walk_back, chip_hidden) or not await wait_until(chip_hidden, 1.0):
		printerr("train_soldier: chip stayed visible after walking away")
		return false
	await snapshot("train-hidden-after-walk")
	return true


func _check_preset_layout(popup: WorldTooltip) -> bool:
	var original := root.size
	var fits := true
	step("check all preset buttons at desktop, wide, compact and portrait sizes")
	for size in [
		Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(960, 540), Vector2i(1080, 1920)
	]:
		root.size = size
		await process_frame
		await process_frame
		if root.size != size or not Bounds.check(self, popup, 3):
			printerr("train_soldier: preset buttons exceed popup bounds at ", size)
			fits = false
			break
		if size == Vector2i(1080, 1920):
			await snapshot("train-ready-portrait")
	root.size = original
	await process_frame
	await process_frame
	return fits


func _train_button(quantity: int) -> Button:
	var paths := {1: TRAIN, 5: TRAIN_FIVE, 10: TRAIN_TEN}
	return current_scene.get_node(paths[quantity])


func _preset_status(quantity: int) -> String:
	var suffix := "" if quantity == 1 else str(quantity)
	var status: RichTextLabel = current_scene.get_node(TRAIN_POPUP + "/Rows/Status" + suffix)
	return " ".join(status.get_parsed_text().split(" ", false)).strip_edges()


func _check_scores_at_gate(map: TileMap, peer: int, gate: Vector2i, chip_hidden: Callable) -> bool:
	var here := map.local_to_map(map.to_local(hero().global_position))
	var gate_route := WalkCells.route(map, here, gate, peer)
	if gate_route.is_empty() or not await _walk_route(map, gate_route):
		printerr("train_soldier: could not return to the gate for the Scores check")
		return false
	if not await _check_score_layout():
		return false
	gate_route.reverse()
	if not await _walk_route(map, gate_route, chip_hidden) or not chip_hidden.call():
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


func _walk_route(map: TileMap, route: Array[Vector2i], stop := Callable()) -> bool:
	for cell in route.slice(1):
		if not await WalkCells.walk(self, map, hero() as CharacterBody2D, cell):
			return false
		if stop.is_valid() and stop.call():
			break
	return true


func _reachable_site(map: TileMap, interaction: Interaction) -> Vector2i:
	var placer := ConstructionPlacer.new(map)
	var proximity := BarracksProximity.new()
	for action in ["", "ui_up", "ui_right", "ui_up", "ui_right", "ui_up", "ui_left"]:
		if not action.is_empty():
			await hold(action, 30)
		var origin := map.local_to_map(map.to_local(hero().global_position))
		var start := map.to_global(map.map_to_local(origin))
		for dy in [-4, -3, -2, 1, 2, 3]:
			for dx in [0, 3, -3, 4, -4, 1, -1]:
				var cell := origin + Vector2i(dx, dy)
				if (
					interaction.in_reach(cell)
					and (
						proximity.distance(map, {"anchor": cell}, start)
						> BarracksProximity.CLOSE + 4.0
					)
					and placer.can_place_geometry(BuildCosts.BARRACKS, [cell]).is_empty()
					and SoldierRequests.spawn_cell(map, cell, 0) != Vector2.INF
				):
					return cell
	return Vector2i.MAX
