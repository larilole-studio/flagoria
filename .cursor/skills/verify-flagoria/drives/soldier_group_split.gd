## fixture
extends "res://.cursor/skills/verify-flagoria/drives/soldier_tactical_orders.gd"
## launch: --seed 7

const DETACH_SIZE := STRIP + "/DetachCount"
const COMPANY_ACTIONS := STRIP + "/CompanyActions"
const AIM_BANNER := SoldierMoveMode.NODE_NAME + "/Banner"

var _detached_name := ""


func _play_client() -> bool:
	if not await _join_fixture_host():
		return false
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	requests.map_order_result.connect(_detachment_result)
	var layout := await _stage_company(map, requests)
	if layout.is_empty() or not await _detach_six(requests, map, layout, true):
		return false
	step("recall both detachments and wait for the company to reform")
	await click(STRIP + "/ScopeRow/All")
	await click(ORDER_ACTIONS + "Follow")
	if not await wait_until(
		func() -> bool:
			var troops := requests.soldiers()
			return troops.size() == 1 and troops[0].member_count() == 20,
		9.0
	):
		printerr("detach: troops did not reform after All troops Follow")
		return false
	await snapshot("detachment-recalled")

	step("return the reformed company to its original post for the mouse pass")
	var company := requests.soldiers()[0] as Soldier
	var post := map.to_global(map.map_to_local(layout[0]))
	await _click_map(map, company.global_position)
	await click(ORDER_ACTIONS + "Defend")
	await _click_map(map, post)
	if not await wait_until(
		func() -> bool: return company.order == "guard" and company.position.distance_to(post) < 1,
		6.0
	):
		return false
	return await _detach_six(requests, map, layout, false)


func _stage_company(map: TileMap, requests: SoldierRequests) -> Array[Vector2i]:
	await hold("ui_down", 8)
	await hold("ui_right", 85)
	await hold("ui_up", 22)
	if not await wait_until(func() -> bool: return hero().velocity.is_zero_approx(), 3.0):
		return []
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var layout := _layout(map, origin)
	if layout.is_empty() or not _fixture("company", map, [layout[0]]):
		return []
	if not await wait_until(func() -> bool: return requests.has_node("orders_company"), 5.0):
		return []
	return layout


func _detach_six(
	requests: SoldierRequests, map: TileMap, layout: Array[Vector2i], touch: bool
) -> bool:
	step("detach six by %s" % ("touch" if touch else "mouse"))
	_detached_name = ""
	var origin := map.to_global(map.map_to_local(layout[0]))
	var target := map.to_global(map.map_to_local(layout[3]))
	if not await _arm_detachment(map, layout[0], touch):
		return false
	if touch:
		await tap_cell(layout[3])
	else:
		await _click_map(map, target)

	var command := hero().get_node("SoldierCommand") as SoldierCommand
	if not await wait_until(
		func() -> bool:
			return (
				not _detached_name.is_empty()
				and command.selected_names() == PackedStringArray([_detached_name])
				and requests.soldiers().size() == 2
			),
		5.0
	):
		printerr("detach: accepted detachment did not become the selection")
		return false
	var sent := requests.get_node(NodePath(_detached_name)) as Soldier
	var troops := requests.soldiers()
	if troops.size() != 2 or sent.member_count() != 6:
		return false
	var kept := troops[0] as Soldier if troops[0] != sent else troops[1] as Soldier
	if not await wait_until(
		func() -> bool: return sent.order == "guard" and sent.position.distance_to(target) < 1, 6.0
	):
		printerr("detach: six did not reach their Defend post")
		return false
	var cell := layout[0]
	var anchors_ok := (
		not touch
		or (
			sent.member_anchors.count(cell) == 6
			and kept.member_anchors.count(cell) == 3
			and kept.member_anchors.count(cell + Vector2i.RIGHT) == 11
		)
	)
	if sent.hp != 24 or kept.hp != 54 or kept.member_count() != 14 or not anchors_ok:
		return false
	await snapshot("detachment-selected" if touch else "detachment-selected-mouse")

	return await _hold_detachment(sent, kept, origin, command)


func _arm_detachment(map: TileMap, source_cell: Vector2i, touch: bool) -> bool:
	if touch:
		await tap_cell(source_cell)
	else:
		await _click_map(map, map.to_global(map.map_to_local(source_cell)))
	await click(COMPANY_ACTIONS + "/Detach")
	var count := current_scene.get_node(DETACH_SIZE + "/Count") as Label
	if not count.is_visible_in_tree() or count.text != "10 of 20":
		return false
	for i in 4:
		await click(DETACH_SIZE + "/Less")
	if count.text != "6 of 20":
		return false
	if touch and not await _check_layouts(ORDERS_BUTTON + "/Strip", "detach-count"):
		return false
	await click(DETACH_SIZE + "/Aim")
	if touch and not await _check_layouts(AIM_BANNER, "detach-aim"):
		return false
	return true


func _hold_detachment(
	sent: Soldier, kept: Soldier, origin: Vector2, command: SoldierCommand
) -> bool:
	step("issue Hold here to the selected six")
	await click(ORDER_ACTIONS + "Defend")
	await click(AIM_BANNER + "/Actions/Hold")
	var held := await wait_until(func() -> bool: return sent.order == "hold", 3.0)
	var other_unchanged := (
		kept.order == "guard"
		and kept.move_target == origin
		and kept.position.distance_to(origin) < 1
	)
	if not held or not other_unchanged or _detached_name not in command.selected_names():
		printerr("detach: follow-up affected the wrong formation")
		return false
	await click(ORDERS_BUTTON)
	return true


func _detachment_result(_sequence: int, accepted: bool, formation_name: String) -> void:
	if accepted and not formation_name.is_empty():
		_detached_name = formation_name


func _check_layouts(path: String, shot: String) -> bool:
	var original := root.size
	var panel := current_scene.get_node(path) as Control
	var valid := true
	for viewport in [
		Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(960, 540), Vector2i(1080, 1920)
	]:
		root.size = viewport
		await process_frame
		await process_frame
		var view := root.get_visible_rect()
		var bounds := panel.get_global_rect()
		if root.size != viewport or not view.encloses(bounds) or not panel.is_visible_in_tree():
			valid = false
		for button: Button in panel.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and not bounds.encloses(button.get_global_rect()):
				valid = false
		if viewport in [Vector2i(1920, 1080), Vector2i(1080, 1920)]:
			var suffix := "landscape" if viewport.x > viewport.y else "portrait"
			await snapshot(shot + "-" + suffix)
	root.size = original
	await process_frame
	await process_frame
	return valid


func _click_map(map: TileMap, world_at: Vector2) -> void:
	var at := to_window(map, map.to_local(world_at))
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame
