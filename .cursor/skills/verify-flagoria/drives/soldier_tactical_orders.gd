## fixture
extends "res://.cursor/skills/verify-flagoria/drives/command_soldiers.gd"
## launch: --seed 7

const ORDERS_BUTTON := "CanvasLayer1/SoldierOrderButton"
const STRIP := ORDERS_BUTTON + "/Strip/Rows"
const ORDER_ACTIONS := STRIP + "/Actions/"
const FormationArt := preload("res://Scripts/mechanics/npcs/soldier_art.gd")
const PROBE := "res://tests/soldier_sync_probe.gd"

var _squad: Array[Soldier] = []
var _reply: Array[bool] = []
var _host_output := ""
var _host_pid := -1


func run() -> void:
	var ok := await _play_client()
	if _host_pid > 0:
		FileAccess.open(_host_output + ".stop", FileAccess.WRITE)
		if not await wait_until(func() -> bool: return not OS.is_process_running(_host_pid), 5.0):
			OS.kill(_host_pid)
			ok = false
	done(ok)


func _join_fixture_host() -> bool:
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, START_TIMEOUT_S):
		printerr("tactical orders: main menu did not open")
		return false
	var port := _start_host()
	if (
		port == 0
		or not await wait_until(
			func() -> bool:
				return FileAccess.file_exists(
					_host_output.get_base_dir().path_join("host_listening")
				),
			START_TIMEOUT_S
		)
	):
		printerr("tactical orders: fixture host did not listen")
		return false
	step("join the fixture host")
	await click(MULTIPLAYER_BUTTON)
	current_scene.address_entry.text = "127.0.0.1:%d" % port
	await click(JOIN_BUTTON)
	if not await wait_until(
		func() -> bool: return hero() != null and not get_multiplayer().is_server(), 20.0
	):
		printerr("tactical orders: client did not join")
		return false
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	return true


func _play_client() -> bool:
	if not await _join_fixture_host():
		return false
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	requests.map_order_result.connect(
		func(_seq: int, accepted: bool, _formation_name: String) -> void: _reply.append(accepted)
	)
	var layout := await _prepare_squad(requests, map)
	if layout.is_empty():
		return false
	if not await _scoped_defend(map, layout):
		return false
	if not await _attack(requests, map, layout[3]):
		return false
	await click(ORDERS_BUTTON)
	await click(STRIP + "/ScopeRow/All")
	await click(ORDER_ACTIONS + "Follow")
	if not await wait_until(func() -> bool: return _all_order("follow"), 3.0):
		printerr("scoped orders: All troops did not recall both formations")
		return false
	await snapshot("all-troops-follow")
	return await _stale_scope(requests, map, layout[3])


func _prepare_squad(requests: SoldierRequests, map: TileMap) -> Array[Vector2i]:
	if current_scene.get_node(ORDERS_BUTTON).visible:
		printerr("tactical orders: Orders visible without local troops")
		return []
	await hold("ui_down", 8)
	await hold("ui_right", 85)
	await hold("ui_up", 22)
	if not await wait_until(func() -> bool: return hero().velocity.is_zero_approx(), 3.0):
		return []
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var owner := get_multiplayer().get_unique_id()
	var sight := float(Tuning.value(&"soldiers.sight_range"))
	# Guard will leave its assigned position to engage threats in sight.
	var layout := _layout(
		map,
		origin,
		func(cell: Vector2i) -> bool:
			var at := map.to_global(map.map_to_local(cell))
			return SoldierTarget.at_point(map.get_parent(), at, owner, sight).is_empty()
	)
	if layout.is_empty() or not _fixture("squad", map, layout.slice(0, 2)):
		printerr("tactical orders: could not place walkable fixture")
		return []
	if not await wait_until(func() -> bool: return requests.soldiers().size() == 2, 5.0):
		printerr("tactical orders: no replicated squad")
		return []
	_squad.assign(requests.soldiers())
	if not _squad.all(func(unit: Soldier) -> bool: return unit.is_owned_alive(owner)):
		return []
	return layout


func _start_host() -> int:
	var socket := PacketPeerUDP.new()
	if socket.bind(0, "127.0.0.1") != OK:
		return 0
	var port := socket.get_local_port()
	socket.close()
	var dir := OS.get_user_data_dir().path_join("886-host")
	var args := PackedStringArray()
	for kind in ["DATA", "CONFIG", "CACHE"]:
		var scratch := dir.path_join(kind.to_lower())
		DirAccess.make_dir_recursive_absolute(scratch)
		args.append("XDG_%s_HOME=%s" % [kind, scratch])
	_host_output = dir.path_join("p0.json")
	var fixture := WorldSave.new(root.get_node("MapGen").params)
	# Keep nearby castle defenders from interrupting the HUD demonstration.
	fixture.tuning_overrides = {"soldiers.sight_range": 16}
	var saved := MapSave.save_world(fixture, "886-hud")
	if not saved["error"].is_empty():
		return 0
	(
		args
		. append_array(
			[
				OS.get_executable_path(),
				"--headless",
				"--path",
				ProjectSettings.globalize_path("res://"),
				"--script",
				PROBE,
				"--",
				"--host",
				"--mode=hud",
				"--port=%d" % port,
				"--save=" + ProjectSettings.globalize_path(saved["path"]),
				"--out=" + _host_output,
			]
		)
	)
	_host_pid = OS.create_process("env", args)
	return port if _host_pid > 0 else 0


func _fixture(stage: String, map: TileMap, cells: Array[Vector2i]) -> bool:
	var positions := []
	for cell in cells:
		var at := map.to_global(map.map_to_local(cell))
		positions.append([at.x, at.y])
	var path := _host_output + ".step"
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"step": stage, "positions": positions}))
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK


func _scoped_defend(map: TileMap, layout: Array[Vector2i]) -> bool:
	step("select one formation and defend with only that formation")
	var kept_at := _squad[1].position
	await _tap_formation(_squad[0])
	var scope := current_scene.get_node(STRIP + "/ScopeRow/Scope") as Label
	if not scope.is_visible_in_tree() or scope.text != "Squad 1 · 1":
		printerr("scoped orders: map tap did not select the first formation")
		return false
	await snapshot("company-orders")
	await click(ORDER_ACTIONS + "Defend")
	var mode := current_scene.get_node(SoldierMoveMode.NODE_NAME) as SoldierMoveMode
	await snapshot("scoped-defend-armed")
	var at := to_window(map, map.map_to_local(layout[3]))
	await drag_touch(at, at + root.get_final_transform().basis_xform(Vector2(24, 0)))
	if not mode.active or not _reply.is_empty() or not _all_order("hold"):
		printerr("scoped orders: drag changed the aim state or orders: ", mode.active, ", ", _reply)
		return false
	await click(SoldierMoveMode.NODE_NAME + "/Banner/Actions/Cancel")
	if mode.active or not _reply.is_empty() or not _all_order("hold"):
		return false
	await click(ORDERS_BUTTON)
	await click(ORDER_ACTIONS + "Defend")
	await tap_cell(layout[3])
	var goal := map.to_global(map.map_to_local(layout[3]))
	if not await wait_until(
		func() -> bool:
			return _squad[0].order == "guard" and _squad[0].position.distance_to(goal) < 1.0,
		6.0
	):
		printerr("scoped orders: selected formation did not reach Defend")
		return false
	if (
		mode.active
		or _reply != [true]
		or _squad[1].order != "hold"
		or _squad[1].position != kept_at
	):
		printerr("scoped orders: unselected formation changed")
		return false
	await snapshot("company-defending")
	await click(ORDERS_BUTTON)
	await click(ORDER_ACTIONS + "Defend")
	await click(SoldierMoveMode.NODE_NAME + "/Banner/Actions/Hold")
	return await wait_until(func() -> bool: return _all_order("hold"), 2.0)


func _attack(requests: SoldierRequests, map: TileMap, field: Vector2i) -> bool:
	step("retry Focus attack after picking an empty point")
	await click(ORDERS_BUTTON)
	await click(ORDER_ACTIONS + "Focus")
	var mode := current_scene.get_node(SoldierMoveMode.NODE_NAME) as SoldierMoveMode
	await tap_cell(_empty_attack_cell(map))
	if not await wait_until(func() -> bool: return _reply == [true, false], 3.0):
		return false
	if not mode.active or not _all_order("hold") or not _fixture("target", map, [field]):
		return false
	if not await wait_until(func() -> bool: return requests.has_node("orders_enemy"), 5.0):
		return false
	var enemy := requests.get_node("orders_enemy") as Soldier
	var hp := enemy.hp
	await tap_cell(map.local_to_map(map.to_local(enemy.global_position)))
	if not await wait_until(func() -> bool: return _reply == [true, false, true], 3.0):
		return false
	await snapshot("scoped-focus-attack")
	return (
		not mode.active
		and _squad[1].order == "hold"
		and await wait_until(
			func() -> bool: return not is_instance_valid(enemy) or enemy.hp < hp, 6.0
		)
	)


func _stale_scope(requests: SoldierRequests, map: TileMap, field: Vector2i) -> bool:
	step("remove a selected recipient while Defend is armed")
	await _tap_formation(_squad[0])
	await click(ORDER_ACTIONS + "Defend")
	var mode := current_scene.get_node(SoldierMoveMode.NODE_NAME) as SoldierMoveMode
	if not mode.active or not _fixture("remove", map, []):
		return false
	if not await wait_until(func() -> bool: return not requests.has_node("orders_0"), 5.0):
		return false
	await tap_cell(field)
	return not mode.active and _reply == [true, false, true] and _squad[1].order == "follow"


func _tap_formation(unit: Soldier) -> void:
	# A foot-cell tap can also hit the soldier in the row below.
	var at := to_window(unit, FormationArt.body_rect(unit.member_count()).get_center())
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func drag_touch(from: Vector2, to: Vector2) -> void:
	var press := InputEventScreenTouch.new()
	press.position = from
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.position = to
	drag.relative = to - from
	Input.parse_input_event(drag)
	await process_frame
	var release := InputEventScreenTouch.new()
	release.position = to
	Input.parse_input_event(release)
	await process_frame


func _empty_attack_cell(map: TileMap) -> Vector2i:
	var origin := map.local_to_map(map.to_local(hero().global_position))
	for off in [Vector2i.ZERO, Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2)]:
		var cell: Vector2i = origin + off
		var at := map.to_global(map.map_to_local(cell))
		var enemy := SoldierTarget.at_point(
			map.get_parent(),
			at,
			get_multiplayer().get_unique_id(),
			SoldierFormations.ATTACK_PICK_RADIUS
		)
		if enemy.is_empty():
			return cell
	return origin


func _all_order(order: String) -> bool:
	return _squad.all(func(unit: Soldier) -> bool: return unit.order == order)
