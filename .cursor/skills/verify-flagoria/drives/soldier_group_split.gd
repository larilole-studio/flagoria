## fixture
extends "res://.cursor/skills/verify-flagoria/drives/command_soldiers.gd"
## launch: --seed 7

const SPLIT := "CanvasLayer1/SoldierOrderButton/Strip/Rows/CompanyActions/Split"
const POPUP := "CanvasLayer1/SoldierSplitPopover"
const COUNT := POPUP + "/Rows/Stepper/Count"
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	await hold("ui_down", 8)
	await hold("ui_right", 38)
	await hold("ui_up", 22)
	if not await wait_until(func() -> bool: return hero().velocity.is_zero_approx(), 3.0):
		done(false)
		return
	var layout := _layout(map, map.local_to_map(map.to_local(hero().global_position)))
	if layout.is_empty():
		printerr("split: no clear formation route near spawn")
		done(false)
		return
	var company_cell := layout[0]
	var destination_cell := layout[3]
	for offset in [Vector2i(0, 4), Vector2i(0, 3), Vector2i(-4, 2), Vector2i(0, -4)]:
		if _clear_line(map, company_cell, company_cell + offset):
			destination_cell = company_cell + offset
			break
	var origin := map.to_global(map.map_to_local(company_cell))
	var target := map.to_global(map.map_to_local(destination_cell))
	# Keep roaming mobs outside the fixture troop's guard and pursuit radius.
	Tuning.set_value(&"soldiers.sight_range", 16)
	var members: Array[Vector2i] = []
	members.resize(20)
	members.fill(layout[0])
	var company := requests.spawn_saved(
		{
			"name": "split_company",
			"owner": get_multiplayer().get_unique_id(),
			"pos": origin,
			"order": "guard",
			"move_target": origin,
			"members": members,
			"hp": 78
		}
	)
	await process_frame

	step("tap the company and check the popover")
	await tap_cell(layout[0])
	await click(SPLIT)
	var popup := current_scene.get_node_or_null(POPUP) as WorldTooltip
	if popup == null or not _count_is(10) or not Bounds.check(self, popup, 5):
		printerr("split: company tap did not open the half-count popover")
		done(false)
		return

	if not await _pick_six(map, layout[0], popup, company):
		done(false)
		return
	await snapshot("split-popover")

	step("tap the second destination and wait for the detachment to arrive")
	await tap_cell(destination_cell)
	var arrived := await wait_until(
		func() -> bool: return _split_arrived(requests, origin, target), 6.0
	)
	if not arrived or popup.visible:
		for unit: Soldier in requests.soldiers():
			printerr(
				(
					"split: %d soldiers at %s, %s toward %s"
					% [unit.member_count(), unit.global_position, unit.order, unit.move_target]
				)
			)
		done(false)
		return
	await snapshot("split-arrived")

	step("check the popover at desktop and mobile viewport sizes")
	await tap_cell(layout[0])
	await click(SPLIT)
	done(await _check_layouts(popup))


func _pick_six(map: TileMap, cell: Vector2i, popup: WorldTooltip, company: Soldier) -> bool:
	step("dismiss by tapping the company again and reopen by mouse")
	await tap_cell(cell)
	if popup.visible or not is_instance_valid(company) or company.order != "guard":
		printerr(
			"split: tapping the selected company changed its order or left the popover visible"
		)
		return false
	await _click_map_cell(map, cell)
	await click(SPLIT)
	if not popup.visible or not _count_is(10):
		return false

	step("check All, Half, 5 and the stepper")
	await click(POPUP + "/Rows/Presets/All")
	var ok := _count_is(20)
	await click(POPUP + "/Rows/Presets/Half")
	ok = ok and _count_is(10)
	await click(POPUP + "/Rows/Presets/Five")
	ok = ok and _count_is(5)
	await click(POPUP + "/Rows/Stepper/Less")
	ok = ok and _count_is(4)
	await click(POPUP + "/Rows/Stepper/More")
	await click(POPUP + "/Rows/Stepper/More")
	if not ok or not _count_is(6):
		printerr("split: presets or stepper selected the wrong count")
		return false
	return true


func _count_is(expected: int) -> bool:
	var count := current_scene.get_node_or_null(COUNT) as Label
	return count != null and count.text == "Send %d of 20" % expected


func _check_layouts(popup: WorldTooltip) -> bool:
	var original := root.size
	var ok := true
	for viewport in [
		Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(960, 540), Vector2i(1080, 1920)
	]:
		root.size = viewport
		await process_frame
		await process_frame
		ok = root.size == viewport and Bounds.check(self, popup, 5) and ok
	root.size = original
	await process_frame
	await process_frame
	return ok


func _click_map_cell(map: TileMap, cell: Vector2i) -> void:
	var at := to_window(map, map.map_to_local(cell))
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func _split_arrived(requests: SoldierRequests, origin: Vector2, target: Vector2) -> bool:
	var troops := requests.soldiers()
	if troops.size() != 2:
		return false
	var kept := false
	var sent := false
	for unit: Soldier in troops:
		if unit.member_count() == 14:
			kept = (
				unit.order == "guard"
				and unit.move_target == origin
				and unit.hp == 54
				and unit.global_position.distance_to(origin) < 1.0
			)
		elif unit.member_count() == 6:
			sent = (
				unit.order == "hold"
				and unit.move_target == target
				and unit.hp == 24
				and unit.global_position.distance_to(target) < 1.0
			)
	return kept and sent
