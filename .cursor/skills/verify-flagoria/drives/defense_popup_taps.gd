extends "res://tests/helpers/dedicated_rejoin_fixture.gd"
## launch: --seed 11

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const CASTLE_POPUP := "CanvasLayer1/ProductionLevel"
const TOWER_POPUP := "CanvasLayer1/TowerUpgrade"
const BUILDINGS := "CanvasLayer1/BuildingsButton"
const PHONE := Vector2i(960, 540)
const RAID_MOB := "World/Mobs/DefensePopupRaider"

var _castle: Vector2i
var _tower: Vector2i


func exercise() -> bool:
	if not await _prepare():
		return false
	await tap_key(KEY_1)
	await _zoom_out()

	step("open the castle and tower on the first touch with Sword selected")
	var castle_opens := await _open(CASTLE_POPUP, _castle)
	var tower_opens := await _open(TOWER_POPUP, _tower)
	if not castle_opens or not tower_opens or not await _check_range_gesture():
		return false
	step("buy two upgrades for each structure through the popups")
	for level in [1, 2]:
		if (
			not await _buy(CASTLE_POPUP, _castle, level)
			or not await _buy(TOWER_POPUP, _tower, level)
		):
			return false
	if not await _repeat_taps(12) or not await _fight() or not await _repeat_taps(12):
		return false
	if not await _rejoin() or not await _repeat_taps(12):
		return false
	return (
		await _capture_popups()
		and await _check_pinch()
		and read_server().get("errors", []).is_empty()
	)


func _prepare() -> bool:
	root.size = PHONE
	step("join a seeded dedicated WebSocket server at phone size")
	if not await start_server("") or not await join_server(""):
		return fail_row("dedicated join did not finish")
	if not await wait_until(current_scene.get_node("PlayerSessions").is_admin.bind(peer_id()), 5.0):
		return fail_row("fixture admin did not replicate")
	await grant_resources()
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	for entry: Dictionary in map.placed_structures().values():
		if entry.name == "castle" and entry.owner == peer_id():
			_castle = entry.anchor
			break
	if map.structure_placement_at(_castle).get("owner") != peer_id():
		return fail_row("client has no owned castle")
	if not await WalkCells.follow(self, map, hero(), _castle + Vector2i(0, 3)):
		return fail_row("could not walk to the castle gate")
	return await _build_tower(map)


func _rejoin() -> bool:
	step("drop the link and reopen both popups after rejoining under a new peer ID")
	var old_peer := peer_id()
	if not await disconnect_until_rejoin():
		return fail_row("the lost link did not offer Rejoin")
	await click(REJOIN)
	if (
		not await wait_until(
			func() -> bool: return match_visible() and peer_id() > 1 and peer_id() != old_peer,
			START_TIMEOUT_S
		)
		or not await dismiss_away_summary()
	):
		return fail_row("could not restore the match after rejoin")
	var restored: TileMap = current_scene.get_node(WORLD_MAP)
	for cell in [_castle, _tower]:
		var entry: Dictionary = restored.structure_placement_at(cell)
		if entry.get("owner") != peer_id() or entry.get("upgrade_level") != 2:
			return fail_row("rejoin did not restore ownership and upgrades at %s" % cell)
	await tap_key(KEY_1)
	await _zoom_out()
	return true


func _capture_popups() -> bool:
	if root.size != PHONE:
		return fail_row("phone viewport changed size")
	if (
		not await _open(CASTLE_POPUP, _castle)
		or not Bounds.check(self, current_scene.get_node(CASTLE_POPUP), 5)
	):
		return false
	await snapshot("phone-castle")
	if (
		not await _open(TOWER_POPUP, _tower)
		or not Bounds.check(self, current_scene.get_node(TOWER_POPUP), 2)
	):
		return false
	await snapshot("phone-tower")
	return true


func _build_tower(map: TileMap) -> bool:
	step("place a tower near the castle through the building picker")
	await tap_key(KEY_3)
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.TOWER)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	if interaction.build.tool != BuildPlacement.Tool.TOWER:
		return fail_row("the building picker did not select Tower")
	var center := root.get_visible_rect().get_center()
	var world_center := map.local_to_map(map.to_local(interaction.to_world(center)))
	var origin := (
		interaction.build.cost_cell if interaction.build.has_pointer_origin() else world_center
	)
	var placer := ConstructionPlacer.new(map)
	for x in [4, -4, 5, -5, 3, -3]:
		for y in [1, 0, 2, 3, -1, 4]:
			var cell := world_center + Vector2i(x, y)
			if (
				interaction.in_reach(cell)
				and placer.can_place_geometry(BuildCosts.TOWER, [cell]).is_empty()
			):
				_tower = cell
				break
		if _tower != Vector2i.ZERO:
			break
	if _tower == Vector2i.ZERO:
		return fail_row("no clear tower site in reach")
	var end := root.get_final_transform() * (center + Vector2(32, -40))
	var offset := (
		to_window(map, map.map_to_local(_tower)) - to_window(map, map.map_to_local(origin))
	)
	await BuildDrag.drag_touch(self, end - offset, end)
	if not await wait_until(
		func() -> bool: return map.structure_placement_at(_tower).get("name") == DefenseStats.WOOD,
		5.0
	):
		return fail_row("the tower placement did not replicate at %s" % _tower)
	return true


func _open(path: String, cell: Vector2i) -> bool:
	var popup: WorldTooltip = current_scene.get_node(path)
	if not await _dismiss():
		return false
	if not _cell_is_tappable(cell):
		return fail_row("tap target %s for %s is obscured" % [cell, path.get_file()])
	await tap_cell(cell)
	if not popup.is_visible_in_tree() or not popup.get_node("Rows/Upgrade").is_visible_in_tree():
		return fail_row("one touch at %s did not open %s" % [cell, path.get_file()])
	var land: LandScore = current_scene.get_node("World/LandScore")
	if land.selected_tower >= 0:
		return fail_row("a quick tap changed the range selection")
	return true


func _check_range_gesture() -> bool:
	if not await _dismiss():
		return false
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var land: LandScore = current_scene.get_node("World/LandScore")
	var tower_id := int(map.structure_placement_at(_tower)["id"])
	var castle_id := int(map.structure_placement_at(_castle)["id"])
	var tower_popup: WorldTooltip = current_scene.get_node(TOWER_POPUP)
	var castle_popup: WorldTooltip = current_scene.get_node(CASTLE_POPUP)
	step("touch and mouse holds toggle the tower and castle ranges")
	var shown_while_held := func() -> void:
		await create_timer(0.55).timeout
		if land.selected_tower == tower_id:
			await snapshot("phone-tower-range-on")
	await tap_cell(_tower, shown_while_held)
	if (
		land.selected_tower != tower_id
		or land.selected_firing_range() <= 0.0
		or tower_popup.is_visible_in_tree()
	):
		return fail_row("a touch hold did not display the tower range")
	await _mouse_hold(map, _tower)
	if land.selected_tower != -1:
		return fail_row("a mouse hold did not hide the tower range")
	await snapshot("phone-tower-range-off")
	await _mouse_hold(map, _castle)
	if land.selected_tower != castle_id or castle_popup.is_visible_in_tree():
		return fail_row("a mouse hold did not display the castle range")
	await snapshot("phone-castle-range-on")
	await tap_cell(_castle, func() -> void: await create_timer(0.55).timeout)
	if land.selected_tower != -1:
		return fail_row("a touch hold did not hide the castle range")
	await snapshot("phone-castle-range-off")

	step("drag from the tower and back before letting go")
	var at := to_window(map, map.map_to_local(_tower))
	await tap_cell(_tower, func() -> void: await _drag_and_hold(at))
	return (
		(land.selected_tower == -1 and not tower_popup.is_visible_in_tree())
		or fail_row("returning a dragged finger to the tower triggered an action")
	)


func _check_pinch() -> bool:
	if not await _dismiss():
		return false
	step("pinch with one finger starting on the tower")
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var at := to_window(map, map.map_to_local(_tower))
	var camera := hero().get_node("Camera2D") as Camera2D
	var zoom_before := camera.zoom
	await tap_cell(_tower, func() -> void: await _pinch_and_hold(at))
	var land: LandScore = current_scene.get_node("World/LandScore")
	var popup: WorldTooltip = current_scene.get_node(TOWER_POPUP)
	if camera.zoom.is_equal_approx(zoom_before):
		return fail_row("the pinch did not zoom the camera")
	return (
		(land.selected_tower == -1 and not popup.is_visible_in_tree())
		or fail_row("a pinch on the tower triggered a structure action")
	)


func _drag_and_hold(at: Vector2) -> void:
	for point in [at + Vector2(0, 40), at]:
		var drag := InputEventScreenDrag.new()
		drag.position = point
		Input.parse_input_event(drag)
		await process_frame
	await create_timer(0.55).timeout


func _pinch_and_hold(at: Vector2) -> void:
	var second := InputEventScreenTouch.new()
	second.index = 1
	second.position = at + Vector2(0, -40)
	second.pressed = true
	Input.parse_input_event(second)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.index = second.index
	drag.position = second.position + Vector2(0, -24)
	Input.parse_input_event(drag)
	await create_timer(0.55).timeout
	var release := InputEventScreenTouch.new()
	release.index = second.index
	release.position = drag.position
	Input.parse_input_event(release)
	await process_frame


func _mouse_hold(map: TileMap, cell: Vector2i) -> void:
	var at := to_window(map, map.map_to_local(cell))
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		if pressed:
			await create_timer(0.55).timeout
	await process_frame


func _zoom_out() -> void:
	var zoom := InputEventMagnifyGesture.new()
	zoom.position = root.get_final_transform() * root.get_visible_rect().get_center()
	zoom.factor = 0.75
	Input.parse_input_event(zoom)
	Input.flush_buffered_events()
	await process_frame
	await process_frame


func _cell_is_tappable(cell: Vector2i) -> bool:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var screen := map.get_global_transform_with_canvas() * map.map_to_local(cell)
	return root.get_visible_rect().has_point(screen) and not interaction.touch_on_hud(screen)


func _dismiss() -> bool:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var popups: Array[Control] = [
		current_scene.get_node(CASTLE_POPUP), current_scene.get_node(TOWER_POPUP)
	]
	var view := root.get_visible_rect()
	var canvas := map.get_global_transform_with_canvas()
	var local_view := canvas.affine_inverse() * view
	var first := map.local_to_map(local_view.position)
	var last := map.local_to_map(local_view.end)
	for y in range(last.y, first.y - 1, -1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var local := map.map_to_local(cell)
			var screen := canvas * local
			if (
				view.has_point(screen)
				and not interaction.touch_on_hud(screen)
				and not popups.any(_covers_point.bind(screen))
				and map.is_clear_ground(cell)
				and not map.has_wall(cell)
				and StructureTap.placement_at(map, map.to_global(local)).is_empty()
			):
				await tap_cell(cell)
				var land: LandScore = current_scene.get_node("World/LandScore")
				if popups.any(func(popup: Control) -> bool: return popup.is_visible_in_tree()):
					return fail_row("clear ground did not dismiss the upgrade popup")
				if land.selected_tower >= 0:
					return fail_row("clear ground did not dismiss the tower range")
				return true
	return fail_row("no visible clear ground outside the popups and HUD")


func _covers_point(popup: Control, screen: Vector2) -> bool:
	var local := popup.get_global_transform_with_canvas().affine_inverse() * screen
	return popup.is_visible_in_tree() and Rect2(Vector2.ZERO, popup.size).grow(8.0).has_point(local)


func _buy(path: String, cell: Vector2i, level: int) -> bool:
	if not await _open(path, cell):
		return false
	var button_path := path + "/Rows/Upgrade"
	await click(button_path)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var button: Button = current_scene.get_node(button_path)
	var label := current_scene.get_node_or_null(path + "/Rows/Heading/Level") as Label
	var upgraded := func() -> bool:
		var rendered := (
			label.text == "Lv %d" % (level + 1)
			if label != null
			else button.accessibility_name.begins_with("Upgrade to level %d," % (level + 2))
		)
		return rendered and map.structure_placement_at(cell).get("upgrade_level") == level
	return (
		await wait_until(upgraded, 5.0)
		or fail_row("upgrade to level %d did not replicate at %s" % [level + 1, cell])
	)


func _repeat_taps(count: int) -> bool:
	for turn in count:
		var castle_tap := _castle + Vector2i(0, -4 if turn % 2 else 0)
		var tower_offset: Vector2i = [Vector2i.ZERO, Vector2i.UP, Vector2i(0, -3)][turn % 3]
		if (
			not await _open(CASTLE_POPUP, castle_tap)
			or not await _open(TOWER_POPUP, _tower + tower_offset)
		):
			return false
	return true


func _fight() -> bool:
	step("swing the sword and watch the upgraded tower repel a raider")
	if not await _dismiss():
		return false
	await tap("attack")
	var player := hero()
	if not await wait_until(player.sword_active, 2.0):
		return fail_row("Sword did not enter its active hit window")
	if not await wait_until(func() -> bool: return not player.sword_active(), 2.0):
		return fail_row("Sword did not complete its active hit window")
	if not _spawn_raider():
		return false
	var guns: TowerGuns = current_scene.get_node("World/TowerGuns")
	var shot_arrived := func() -> bool:
		for arrow in guns.arrows:
			if str(arrow.target_path).ends_with("/" + RAID_MOB.get_file()):
				return true
		return false
	if not await wait_until(shot_arrived, 4.0):
		return fail_row("the client did not see the tower shoot the raider")
	return (
		await wait_until(func() -> bool: return not current_scene.has_node(RAID_MOB), 4.0)
		or fail_row("the raider did not die after the tower shot")
	)


func _spawn_raider() -> bool:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var target := _tower + Vector2i(0, -4)
	if not map.is_clear_ground(target):
		return fail_row("the raid approach is blocked")
	var path := server_output + ".defense-raid"
	var command := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if command == null:
		return fail_row("could not stage the raider")
	command.store_string("%d,%d" % [target.x, target.y])
	command.close()
	return (
		DirAccess.rename_absolute(path + ".tmp", path) == OK
		or fail_row("could not publish the raid fixture")
	)
