## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const OwnedState := preload("res://Scripts/net/owned_state.gd")
const POPUP := "CanvasLayer1/ProductionLevel"
const ACTION := POPUP + "/Rows/DeclareSiege"
const MARKERS := "World/TowerCapture/HomeProtection"


func run() -> void:
	if not await start_game():
		return
	root.size = Vector2i(960, 540)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var sieges: SiegeWindows = current_scene.get_node("World/SiegeWindows")
	var castles: Array = map.structures_for_sync(true).filter(
		func(row: Array) -> bool: return row[0] == "castle" and row[1] == 1 and row[5]
	)
	if castles.is_empty():
		done(false)
		return
	var anchor: Vector2i = castles[0][2]
	var home_id: int = castles[0][4]
	var marker_path := "%s/%d" % [MARKERS, home_id]
	if current_scene.has_node(marker_path):
		printerr("offline_siege: online home shows a protection shield")
		done(false)
		return
	if not await _declare(sieges, anchor):
		done(false)
		return
	done(await _check_markers(map, sieges, anchor, marker_path))


func _declare(sieges: SiegeWindows, anchor: Vector2i) -> bool:
	var popup: WorldTooltip = current_scene.get_node(POPUP)
	var action: Button = current_scene.get_node(ACTION)
	step("open the home castle menu in Interact mode")
	await tap_key(KEY_3)
	await tap_cell(anchor)
	if not await wait_until(func() -> bool: return action.is_visible_in_tree(), 3.0):
		return false
	await snapshot("home-siege-declaration")
	step("declare the 30-minute siege window through the home castle menu")
	await click(ACTION)
	if not await wait_until(
		func() -> bool: return sieges.is_active(anchor) and action.disabled, 3.0
	):
		printerr("offline_siege: castle menu click did not open a window")
		return false
	await snapshot("home-siege-window-open")
	return await _bounds(popup)


func _check_markers(
	map: TileMap, sieges: SiegeWindows, anchor: Vector2i, marker_path: String
) -> bool:
	var active_state := sieges.save_state()
	var dormant := OwnedState.FIRST_DORMANT_OWNER
	step("view a dormant home after loading closed protection state")
	OwnedState.rebind_world(current_scene.get_node("World"), 1, dormant)
	await process_frame
	if current_scene.has_node(marker_path):
		printerr("offline_siege: an active siege shows a protection shield")
		return false
	var outpost := anchor + Vector2i(14, -3)
	var structures: Array = map.structures_for_sync(true)
	structures.append(["castle", dormant, outpost, 0, 10000, false])
	map.replace_structures(structures)
	sieges.restore({})
	await tap_key(KEY_1)
	await tap_cell(anchor + Vector2i(0, 6))
	await hold("ui_up", 12)
	var shield := current_scene.get_node_or_null(marker_path + "/Shield") as Sprite2D
	var perimeter := current_scene.get_node_or_null(marker_path + "/Perimeter") as Line2D
	if (
		map.structure_placement_at(outpost).get("id") != 10000
		or not map.is_drawn(outpost)
		or current_scene.has_node(MARKERS + "/10000")
	):
		printerr("offline_siege: outpost fixture missing or incorrectly shielded")
		return false
	if not (
		shield != null
		and shield.is_visible_in_tree()
		and perimeter != null
		and perimeter.is_visible_in_tree()
		and _matches_raid_area(perimeter, map.tile_set.tile_size)
	):
		printerr("offline_siege: expected a shield and an outline around the protected tiles")
		return false
	root.size = Vector2i(1280, 960)
	var zoom_out := InputEventMouseButton.new()
	zoom_out.button_index = MOUSE_BUTTON_WHEEL_DOWN
	zoom_out.pressed = true
	Input.parse_input_event(zoom_out)
	await process_frame
	await snapshot("dormant-home-protected")
	step("leave the castle and select it from outside the nearby range")
	await hold("ui_left", 66)
	if not shield.is_visible_in_tree() or perimeter.is_visible_in_tree():
		printerr(
			"offline_siege: leaving did not hide only the perimeter at ",
			map.local_to_map(map.to_local(hero().global_position)),
			" with home at ",
			anchor
		)
		return false
	await tap_key(KEY_3)
	await tap_cell(anchor)
	if not perimeter.is_visible_in_tree():
		printerr("offline_siege: selecting the castle did not show the perimeter")
		return false
	return await _check_expiry(sieges, anchor, marker_path, active_state)


func _check_expiry(
	sieges: SiegeWindows, anchor: Vector2i, marker_path: String, active_state: Dictionary
) -> bool:
	step("restore an active siege, then let its deadline expire")
	var clock: Node = root.get_node("DayNight")
	active_state["deadlines"][WorldSave.cell_key(anchor)] = clock.match_seconds + 0.6
	sieges.restore(active_state)
	await process_frame
	await process_frame
	if current_scene.has_node(marker_path):
		printerr("offline_siege: loading an active siege did not hide the indicators")
		return false
	var restored := await wait_until(
		func() -> bool: return current_scene.has_node(marker_path), 3.0
	)
	if not restored:
		printerr("offline_siege: protection indicators did not return after expiry")
	return restored


func _matches_raid_area(line: Line2D, tile_size: Vector2) -> bool:
	if not line.closed:
		return false
	var points := line.points
	var corners := [
		Vector2(-0.49, -0.49), Vector2(0.49, -0.49), Vector2(0.49, 0.49), Vector2(-0.49, 0.49)
	]
	for y in range(-13, 14):
		for x in range(-13, 14):
			var expected := absi(x) + absi(y) <= 12
			for corner: Vector2 in corners:
				var point := (Vector2(x, y) + corner) * tile_size
				if Geometry2D.is_point_in_polygon(point, points) != expected:
					return false
	return true


func _bounds(popup: WorldTooltip) -> bool:
	var original := root.size
	var passed := true
	for size in [
		Vector2i(1920, 1080),
		Vector2i(2400, 1080),
		Vector2i(960, 540),
		Vector2i(1080, 1920),
		original
	]:
		root.size = size
		await process_frame
		await process_frame
		passed = Bounds.check(self, popup, 3) and passed
	return passed
