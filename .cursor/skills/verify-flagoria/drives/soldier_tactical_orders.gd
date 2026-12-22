## fixture
extends "res://.cursor/skills/verify-flagoria/drives/command_soldiers.gd"
## launch: --seed 7

const ORDERS_BUTTON := "CanvasLayer1/SoldierOrderButton"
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
		func(_seq: int, accepted: bool) -> void: _reply.append(accepted)
	)
	var layout := await _prepare_squad(requests, map)
	if layout.is_empty():
		return false
	var field := layout[3]
	if not await _guard(map, field) or not await _hold_order() or not await _regroup():
		printerr("tactical orders: Guard, Hold, or Regroup did not complete")
		return false
	return await _attack(requests, map, field)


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


func _guard(map: TileMap, field: Vector2i) -> bool:
	step("guard a chosen position")
	if not await _order("guard", "guard-explanation"):
		return false
	var mode: SoldierMoveMode = current_scene.get_node(SoldierMoveMode.NODE_NAME)
	await snapshot("guard-armed")
	await click(SoldierMoveMode.NODE_NAME + "/Banner/Actions/Cancel")
	if mode.active or not _all_order("hold") or not await _order("guard", ""):
		printerr("tactical orders: could not cancel and re-arm Guard")
		return false
	var guard_at := map.to_global(map.map_to_local(field))
	await tap_cell(
		field, func() -> void: await wait_until(func() -> bool: return _all_order("guard"), 2.0)
	)
	if not await wait_until(func() -> bool: return _at_destinations("guard"), 6.0):
		for unit in _squad:
			var enemy := SoldierTarget.at_point(
				map.get_parent(),
				unit.move_target,
				unit.owner_peer,
				Tuning.value(&"soldiers.sight_range")
			)
			if not enemy.is_empty():
				printerr("tactical orders: hostile near Guard destination ", enemy["position"])
		printerr(
			"tactical orders: Guard at ",
			field,
			", replies ",
			_reply,
			", squads ",
			_squad.map(
				func(unit: Soldier) -> Array: return [unit.order, unit.position, unit.move_target]
			)
		)
		return false
	if mode.active or _reply != [true] or not await _hud_order("Guard"):
		return false
	if not _squad.any(func(unit: Soldier) -> bool: return unit.move_target == guard_at):
		return false
	await snapshot("guard-position")
	return true


func _hold_order() -> bool:
	step("hold the guarded position")
	if not await _order("hold", "hold-explanation"):
		return false
	if not await _hud_order("Hold") or not _all_order("hold"):
		return false
	await snapshot("hold-confirmed")
	return true


func _regroup() -> bool:
	step("regroup around the player")
	if not await _order("regroup", "regroup-explanation"):
		return false
	if not await wait_until(func() -> bool: return _all_order("regroup"), 3.0):
		return false
	if not await _hud_order("Regroup"):
		return false
	var first := _squad[0].move_target
	var second := _squad[1].move_target
	if (
		first == second
		or first.distance_to(hero().position) > 24.0
		or second.distance_to(hero().position) > 24.0
	):
		return false
	if (
		not await wait_until(func() -> bool: return _at_destinations("hold"), 6.0)
		or not await _hud_order("Hold")
	):
		return false
	await snapshot("regrouped")
	return true


func _attack(requests: SoldierRequests, map: TileMap, field: Vector2i) -> bool:
	step("focus on an enemy")
	if not await _order("attack", "attack-explanation"):
		return false
	var mode: SoldierMoveMode = current_scene.get_node(SoldierMoveMode.NODE_NAME)
	if not await _rejected_attack(map, mode):
		return false
	if not _fixture("target", map, [field]):
		return false
	if not await wait_until(func() -> bool: return requests.has_node("orders_enemy"), 5.0):
		printerr("tactical orders: enemy did not replicate")
		return false
	var enemy := requests.get_node("orders_enemy") as Soldier
	var hp := enemy.hp
	var cell := map.local_to_map(map.to_local(enemy.global_position))
	await tap_cell(
		cell, func() -> void: await wait_until(func() -> bool: return _all_order("attack"), 3.0)
	)
	if (
		mode.active
		or _reply != [true, false, true]
		or not _all_order("attack")
		or not await _hud_order("Attack")
	):
		printerr("tactical orders: accepted Attack did not update the HUD: ", _reply)
		return false
	await snapshot("attack-target")
	return await wait_until(
		func() -> bool: return not is_instance_valid(enemy) or enemy.hp < hp, 6.0
	)


func _rejected_attack(map: TileMap, mode: SoldierMoveMode) -> bool:
	var empty: Vector2i = _empty_attack_cell(map)
	await tap_cell(
		empty, func() -> void: await wait_until(func() -> bool: return _reply.size() >= 2, 3.0)
	)
	if _reply != [true, false] or not mode.active or not _all_order("hold"):
		printerr("tactical orders: rejected attack did not stay armed: ", _reply)
		return false
	await snapshot("attack-rejected-still-armed")
	return true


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


func _hud_order(label: String) -> bool:
	var button := current_scene.get_node(ORDERS_BUTTON) as Button
	return await wait_until(
		func() -> bool: return button.tooltip_text == "Soldier orders · " + label, 2.0
	)


func _order(order: String, shot: String) -> bool:
	if not await wait_until(
		func() -> bool: return current_scene.get_node(ORDERS_BUTTON).visible, 3.0
	):
		return false
	await click(ORDERS_BUTTON)
	var radial: RadialMenu = current_scene.get_node(SoldierOrderRadial.RADIAL_PATH)
	var previous := _squad[0].order
	var index := SoldierOrderRadial.ORDERS.find(order)
	if index < 0 or not radial.visible:
		return false
	await _tap_radial(radial, index, 1)
	if not radial.visible or radial.highlighted != index or _squad[0].order != previous:
		return false
	if not shot.is_empty():
		await snapshot(shot)
	await _tap_radial(radial, index)
	return not radial.visible


func _all_order(order: String) -> bool:
	return _squad.all(func(unit: Soldier) -> bool: return unit.order == order)


func _at_destinations(order: String) -> bool:
	return (
		_all_order(order)
		and _squad.all(
			func(unit: Soldier) -> bool: return unit.position.distance_to(unit.move_target) < 1.0
		)
	)
