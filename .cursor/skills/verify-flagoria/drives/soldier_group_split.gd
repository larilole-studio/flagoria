## fixture
extends "res://.cursor/skills/verify-flagoria/drives/soldier_tactical_orders.gd"
## launch: --seed 7

const DETACH_SIZE := STRIP + "/DetachCount"
const SCOPE_ROW := STRIP + "/ScopeRow/"
const AIM_BANNER := SoldierMoveMode.NODE_NAME + "/Banner"
const FormationArt := preload("res://Scripts/mechanics/npcs/soldier_art.gd")

var _detached_name := ""


func _play_client() -> bool:
	if not await _join_fixture_host():
		return false
	root.size = Vector2i(960, 540)
	await process_frame
	await process_frame
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	requests.map_order_result.connect(_detachment_result)
	var posts := await _stage_company(map, requests)
	if posts.is_empty():
		return false
	var command := hero().get_node("SoldierCommand") as SoldierCommand

	if not await _open_all_orders(command):
		return false
	var first := await _split_first(requests, command, map, posts)
	if first == null:
		return false

	step("split another squad from All troops and send it to a second post")
	await _touch_control(SCOPE_ROW + "All")
	await _touch_control(ORDER_ACTIONS + "Split")
	await _touch_control(DETACH_SIZE + "/Less")
	await _touch_control(DETACH_SIZE + "/Half")
	await _touch_control(DETACH_SIZE + "/Aim")
	var second := await _send_detachment(requests, command, map, posts[2], 7, 3)
	if second == null:
		return false
	await snapshot("second-post-marked")
	return await _check_posts(requests, command, map, posts, first, second)


func _open_all_orders(command: SoldierCommand) -> bool:
	step("open Orders by touch and split from All troops")
	await _touch_control(ORDERS_BUTTON)
	var scope := current_scene.get_node(SCOPE_ROW + "Scope") as Label
	if not scope.is_visible_in_tree():
		printerr("split: touching Orders did not open the strip")
		return false
	await snapshot("mobile-orders")
	var split := current_scene.get_node_or_null(ORDER_ACTIONS + "Split") as Button
	if split == null or not split.is_visible_in_tree() or split.disabled:
		printerr("split: All troops has no enabled Split action")
		return false
	if not command.all_selected() or scope.text != "All troops · 20":
		printerr("split: opening Orders did not select all 20 troops")
		return false
	return true


func _split_first(
	requests: SoldierRequests, command: SoldierCommand, map: TileMap, posts: Array[Vector2i]
) -> Soldier:
	await _touch_control(ORDER_ACTIONS + "Split")
	for i in 5:
		await _touch_control(DETACH_SIZE + "/Less")
	await _touch_control(DETACH_SIZE + "/More")
	if not await _check_layouts(ORDERS_BUTTON + "/Strip", "split-count"):
		return null
	await _touch_control(DETACH_SIZE + "/Aim")
	if not await _check_layouts(AIM_BANNER, "split-aim"):
		return null
	var first := await _send_detachment(requests, command, map, posts[1], 6, 2)
	if first != null:
		await snapshot("first-post-marked")
	return first


func _check_posts(
	requests: SoldierRequests,
	command: SoldierCommand,
	map: TileMap,
	posts: Array[Vector2i],
	first: Soldier,
	second: Soldier
) -> bool:
	var original := _world_position(map, posts[0])
	var first_post := _world_position(map, posts[1])
	var second_post := _world_position(map, posts[2])
	if not await wait_until(
		func() -> bool: return _at_post(first, first_post) and _at_post(second, second_post), 8.0
	):
		printerr("split: detached squads did not reach both guard posts")
		return false
	var kept: Soldier
	for troop: Soldier in requests.soldiers():
		if troop != first and troop != second:
			kept = troop
	if kept == null or kept.member_count() != 7 or not _at_post(kept, original):
		printerr("split: remaining seven did not keep their original guard post")
		return false
	if (
		first.hp != 24
		or second.hp != 28
		or kept.hp != 26
		or first.member_anchors.count(posts[0]) != 6
		or second.member_anchors.count(posts[0]) != 3
		or kept.member_anchors.count(posts[0] + Vector2i.RIGHT) != 7
	):
		printerr("split: member origins or pooled health changed")
		return false
	return await _switch_squads(requests, command, first, second, kept)


func _stage_company(map: TileMap, requests: SoldierRequests) -> Array[Vector2i]:
	await hold("ui_down", 8)
	await hold("ui_right", 85)
	await hold("ui_up", 22)
	if not await wait_until(func() -> bool: return hero().velocity.is_zero_approx(), 3.0):
		return []
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var layout := _layout(map, origin)
	if layout.is_empty():
		return []
	var viewport := root.get_visible_rect().grow(-44.0)
	var second := Vector2i.MAX
	for y in range(-3, 4):
		for x in range(-4, 5):
			var cell := origin + Vector2i(x, y)
			if (
				cell.distance_to(layout[0]) >= 3.0
				and cell.distance_to(layout[3]) >= 3.0
				and viewport.has_point(
					map.get_global_transform_with_canvas() * map.map_to_local(cell)
				)
				and _clear_line(map, layout[0], cell)
			):
				second = cell
				break
		if second != Vector2i.MAX:
			break
	if second == Vector2i.MAX or not _fixture("company", map, [layout[0]]):
		printerr("split: could not place the company and two distinct walkable posts")
		return []
	if not await wait_until(func() -> bool: return requests.has_node("orders_company"), 5.0):
		return []
	return [layout[0], layout[3], second]


func _send_detachment(
	requests: SoldierRequests,
	command: SoldierCommand,
	map: TileMap,
	cell: Vector2i,
	count: int,
	formations: int
) -> Soldier:
	_detached_name = ""
	await tap_cell(cell)
	if not await wait_until(
		func() -> bool:
			return (
				not _detached_name.is_empty()
				and command.selected_names() == PackedStringArray([_detached_name])
				and requests.soldiers().size() == formations
			),
		5.0
	):
		printerr("split: accepted detachment did not become the selection at ", cell)
		return null
	var sent := requests.get_node(NodePath(_detached_name)) as Soldier
	if sent.member_count() != count or sent.move_target != _world_position(map, cell):
		printerr("split: detached squad count or guard destination differs from the order")
		return null
	return sent


func _switch_squads(
	requests: SoldierRequests,
	command: SoldierCommand,
	first: Soldier,
	second: Soldier,
	kept: Soldier
) -> bool:
	step("cycle between squads without panning and touch beside a distant squad")
	await _touch_control(SCOPE_ROW + "Previous")
	if command.selected_names().size() != 1 or str(second.name) in command.selected_names():
		printerr("split: Previous did not select another squad")
		return false
	await _touch_control(SCOPE_ROW + "Next")
	if command.selected_names() != PackedStringArray([str(second.name)]):
		printerr("split: Next did not return to the second squad")
		return false
	var outline := FormationArt.body_rect(first.member_count())
	var outside := Vector2(outline.end.x + 5.0, outline.get_center().y)
	await _touch_at(to_window(first, outside))
	if command.selected_names() != PackedStringArray([str(first.name)]):
		printerr("split: touching just outside a squad's sprite did not select it")
		return false
	await snapshot("first-squad-selected")

	await _touch_control(ORDER_ACTIONS + "Defend")
	await _touch_control(AIM_BANNER + "/Actions/Hold")
	if not await wait_until(func() -> bool: return first.order == "hold", 3.0):
		return false
	if second.order != "guard" or kept.order != "guard":
		printerr("split: Hold here affected an unselected formation")
		return false

	return await _recall_all(requests, command)


func _recall_all(requests: SoldierRequests, command: SoldierCommand) -> bool:
	step("select All troops and recall all three squads")
	await _touch_control(ORDERS_BUTTON)
	await _touch_control(SCOPE_ROW + "All")
	var scope := current_scene.get_node(SCOPE_ROW + "Scope") as Label
	if (
		not command.all_selected()
		or command.selected_names().size() != 3
		or scope.text != "All troops · 20"
	):
		printerr("split: All did not select all three squads")
		return false
	await snapshot("all-three-squads")
	await _touch_control(ORDER_ACTIONS + "Follow")
	if not await wait_until(
		func() -> bool:
			var count := 0
			for troop: Soldier in requests.soldiers():
				if troop.order != "follow":
					return false
				count += troop.member_count()
			return count == 20,
		5.0
	):
		printerr("split: All troops Follow did not reach every squad")
		return false
	return true


func _world_position(map: TileMap, cell: Vector2i) -> Vector2:
	return map.to_global(map.map_to_local(cell))


func _at_post(troop: Soldier, post: Vector2) -> bool:
	return (
		troop.order == "guard"
		and troop.move_target == post
		and troop.global_position.distance_to(post) < 1.0
	)


func _detachment_result(_sequence: int, accepted: bool, formation_name: String) -> void:
	if accepted and not formation_name.is_empty():
		_detached_name = formation_name


func _touch_control(path: String) -> void:
	var control := current_scene.get_node(path) as Control
	await _touch_at(to_window(control, control.size / 2.0))


func _touch_at(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame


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
		var hud := current_scene.get_node("CanvasLayer1") as CanvasLayer
		var layout := root.get_node("HudLayout")
		for id in ["joystick", "run", "wheel", "attack"]:
			if bounds.intersects(layout.control_hit_rect(id, hud)):
				valid = false
		for button: Button in panel.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and not bounds.encloses(button.get_global_rect()):
				valid = false
		if viewport in [Vector2i(960, 540), Vector2i(1080, 1920)]:
			var suffix := "landscape" if viewport.x > viewport.y else "portrait"
			await snapshot(shot + "-" + suffix)
	root.size = original
	await process_frame
	await process_frame
	if not valid:
		printerr("split: controls exceeded the viewport bounds in ", shot)
	return valid
