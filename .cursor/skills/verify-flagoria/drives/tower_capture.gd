## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 7
## Seeded build probe, breach, roster and lighting fixtures. Both captures run live.

const FixtureCredit := preload("res://tests/helpers/fixture_credit.gd")
const OwnedState := preload("res://Scripts/net/owned_state.gd")

const CLIENT_JOIN_S := 30.0
const CLIENT_SHOT_S := 20.0
const WALK_LEG_FRAMES := 480
const STILL_FRAMES := 120
const CLOSE_PX := 4.0
const LEG_OK_PX := 5.0


func host_from_menu() -> void:
	var params: MapGenParams = root.get_node("MapGen").params
	params.set_island_size(MapGenParams.MEDIUM)
	await super.host_from_menu()


func run() -> void:
	step("start")
	if not await start_game() or not _listen_for_fixture_players(9786):
		return
	for node in current_scene.get_node("World/Mobs").get_children():
		if node is Mob:
			node.global_position = Vector2(100000, 100000)
	var evidence := OS.get_environment("VERIFY_EVIDENCE_DIR")
	if not evidence.is_empty():
		process_frame.connect(FixtureCredit.apply_pending.bind(current_scene, evidence))
	var client_out := evidence.path_join("client.json") if evidence != "" else ""
	var shot := evidence.path_join("client-captured.png") if evidence != "" else ""
	step("client-join")
	var pid := _launch_client(client_out, shot)
	if pid <= 0:
		printerr("tower capture: the client process did not start")
		done(false)
		return
	if not await wait_until(
		func() -> bool: return _client(client_out).get("ready", false), CLIENT_JOIN_S
	):
		printerr("tower capture: the client did not join: %s" % _client(client_out))
		await _stop_client(pid, client_out)
		done(false)
		return
	step("tower-tool")
	await toggle_mode()
	var it: Node = current_scene.get_node(INTERACTION)
	if not await wait_until(func() -> bool: return it.mode == 1, 2.0):
		printerr("tower capture: interact mode did not open")
		await _stop_client(pid, client_out)
		done(false)
		return
	await click("CanvasLayer1/BuildingsButton")
	var radial: RadialMenu = current_scene.get_node(BuildPlacement.RADIAL_PATH)
	if not radial.visible or radial.option_count() != 8:
		printerr("tower capture: the Tower tool was not visible with a peer connected")
		await _stop_client(pid, client_out)
		done(false)
		return
	await snapshot("tower-tool")
	await click("CanvasLayer1/BuildingsButton")
	step("built")
	if not await wait_until(
		func() -> bool:
			var info := _client(client_out)
			var builder := int(str(info.get("id", "0")))
			return info.get("aside", false) and builder > 1 and _owner() == builder,
		CLIENT_JOIN_S
	):
		printerr("tower capture: the client did not build a tower: %s" % _client(client_out))
		await _stop_client(pid, client_out)
		done(false)
		return
	step("breach-fixture")
	var builder := _owner()
	var sessions := current_scene.get_node("PlayerSessions")
	var clock := root.get_node("DayNight")
	clock.seek_phase("day")
	var map := current_scene.get_node(WORLD_MAP)
	var health: BuildingHealth = current_scene.get_node("World/BuildingHealth")
	var placed: Dictionary = map.placed_structures()
	for id in placed:
		if placed[id].get("start_castle", false) and placed[id]["owner"] == 1:
			health.host_damage(id, health.max_hp(id), builder)
			break
	if (
		not sessions.set_appearance(1, "gold", "cross")
		or not sessions.set_appearance(
			builder, "teal", PlayerAppearance.custom_emblem(0x021f491020e08)
		)
	):
		printerr("tower capture: roster fixture rejected")
		await _stop_client(pid, client_out)
		done(false)
		return
	step("capture")
	var capture: TowerCapture = current_scene.get_node("World/TowerCapture")
	for node in current_scene.get_node("World/Mobs").get_children():
		if node is Mob:
			node.global_position = Vector2(100000, 100000)
	var flag: Vector2i = _flag()
	if not await _walk_to_flag(flag):
		printerr(
			(
				"tower capture: host at %s could not walk within range of flag %s"
				% [hero().global_position, flag]
			)
		)
		await _stop_client(pid, client_out)
		done(false)
		return
	if not await wait_until(
		func() -> bool:
			return capture.progress.values().any(
				func(state: Dictionary) -> bool:
					return state["side"] == 1 and state["progress"] >= 2.0
			),
		5.0
	):
		printerr("tower capture: no progress")
		await _stop_client(pid, client_out)
		done(false)
		return
	await snapshot("peer-before-capture")
	if not await wait_until(func() -> bool: return _owner() == 1, 15.0):
		printerr("tower capture: host did not capture")
		await _stop_client(pid, client_out)
		done(false)
		return
	var cue_playing := capture.get_children().any(
		func(node: Node) -> bool: return node is AudioStreamPlayer2D and node.playing
	)
	if not cue_playing:
		printerr("tower capture: the host capture cue did not start")
		await _stop_client(pid, client_out)
		done(false)
		return
	step("host-capture-cue-playing")
	await snapshot("host-captured")
	step("client-view")
	if (
		shot != ""
		and not await wait_until(
			func() -> bool: return _client(client_out).get("shot", false), CLIENT_SHOT_S
		)
	):
		printerr("tower capture: the client did not save its view: %s" % _client(client_out))
		await _stop_client(pid, client_out)
		done(false)
		return
	if int(_client(client_out).get("capture_cues", 0)) != 1:
		printerr("tower capture: the client did not play exactly one cue")
		await _stop_client(pid, client_out)
		done(false)
		return
	step("recapture")
	var centre: Vector2 = map.to_global(map.map_to_local(flag))
	if not await _walk_leg(hero() as CharacterBody2D, 1, centre.y - 60.0):
		await _stop_client(pid, client_out)
		done(false)
		return
	clock.seek_phase("night")
	FileAccess.open(client_out + ".recapture", FileAccess.WRITE).close()
	if not await wait_until(
		func() -> bool: return _owner() == builder and _client(client_out).get("recaptured", false),
		CLIENT_SHOT_S
	):
		printerr("tower capture: missing peer recapture")
		await _stop_client(pid, client_out)
		done(false)
		return
	await snapshot("peer-recaptured-night")
	step("dormant")
	clock.seek_phase("day")
	var lights := root.get_node("DayNight/NightLights")
	if not await wait_until(func() -> bool: return lights.active_count() == 0, 5.0):
		printerr("tower capture: lights still active in daylight")
		await _stop_client(pid, client_out)
		done(false)
		return
	await _stop_client(pid, client_out)
	if not await wait_until(
		func() -> bool: return _owner() >= OwnedState.FIRST_DORMANT_OWNER, 10.0
	):
		printerr("tower capture: disconnected owner not parked")
		done(false)
		return
	await snapshot("dormant-day")
	step("legacy-fixture")
	var rows: Array = map.structures_for_sync(true)
	for side in [StructurePlacer.OWNER_NEUTRAL, StructurePlacer.OWNER_MOBS]:
		for row in rows:
			if row[0] == "tower_wood":
				row[1] = side
		map.replace_structures(rows)
		if _owner() != side:
			done(false)
			return
		await snapshot("neutral" if side == 0 else "creatures")
	done(true)


func _walk_to_flag(flag: Vector2i) -> bool:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var host := hero() as CharacterBody2D
	var centre := map.to_global(map.map_to_local(flag))
	var spawn_cell := map.local_to_map(map.to_local(host.global_position))
	var gate_exit := map.to_global(map.map_to_local(spawn_cell + Vector2i.DOWN))
	# Seed 7 has a clear eastbound row one cell south of spawn. Follow it
	# to the flag's column, then approach the north edge of the tower.
	step("walk-into-range")
	if not await _walk_leg(host, 1, gate_exit.y):
		printerr(
			"tower capture: south leg failed, want y=%s at %s" % [gate_exit.y, host.global_position]
		)
		return false
	if not await _walk_leg(host, 0, centre.x):
		printerr(
			"tower capture: east leg failed, want x=%s at %s" % [centre.x, host.global_position]
		)
		return false
	var clock := root.get_node("DayNight")
	await snapshot("breached-day")
	clock.seek_phase("night")
	await snapshot("breached-night")
	clock.seek_phase("day")
	var north_y := centre.y - (TowerCapture.CAPTURE_RADIUS - 4.0)
	if not await _walk_leg(host, 1, north_y):
		printerr(
			"tower capture: north leg failed, want y=%s at %s" % [north_y, host.global_position]
		)
		return false
	if host.global_position.distance_to(centre) <= TowerCapture.CAPTURE_RADIUS:
		return true
	printerr(
		(
			"tower capture: after the three legs, host at %s is outside range of %s"
			% [host.global_position, centre]
		)
	)
	return false


func _release_walk() -> void:
	for action: String in ["ui_left", "ui_right", "ui_up", "ui_down"]:
		_action(action, false)


func _walk_leg(host: CharacterBody2D, axis: int, target: float) -> bool:
	## Hold only while the remaining distance is greater than the current
	## stopping distance. Do not stop the loop just because the position is
	## already close: leftover speed would coast past during _wait_still.
	## After each stop, correct if the host is still off the target (a long
	## tick can jump past the coast window). Every wait is a physics-frame
	## budget, not wall-clock time.
	if not await _wait_still(host):
		printerr("tower capture: host still moving at %s before a walk leg" % host.global_position)
		return false
	if absf(target - host.global_position[axis]) <= LEG_OK_PX:
		return true
	var friction: float = float(host.FRICTION)
	var frames := 0
	var corrections := 0
	while corrections < 8 and frames < WALK_LEG_FRAMES:
		corrections += 1
		var remaining: float = target - host.global_position[axis]
		var sign0 := signf(remaining)
		if sign0 == 0.0:
			break
		var action := _axis_action(axis, remaining)
		var stalled := 0
		var last: float = host.global_position[axis]
		while frames < WALK_LEG_FRAMES:
			remaining = target - host.global_position[axis]
			var speed: float = absf(host.velocity[axis])
			if speed <= 8.0 and (absf(remaining) <= LEG_OK_PX or signf(remaining) != sign0):
				_action(action, false)
				break
			var stop_dist: float = (speed * speed) / (2.0 * friction) if friction > 0.0 else 0.0
			if absf(remaining) > stop_dist + CLOSE_PX and signf(remaining) == sign0:
				_action(action, true)
			else:
				_action(action, false)
			await physics_frame
			frames += 1
			var now_pos: float = host.global_position[axis]
			if absf(now_pos - last) < 0.25:
				stalled += 1
				if stalled >= 30 and absf(remaining) > 12.0 and speed <= 8.0:
					_release_walk()
					printerr(
						(
							"tower capture: stalled on axis %d at %s after %d frames, want %s remaining %s"
							% [axis, host.global_position, frames, target, remaining]
						)
					)
					return false
			else:
				stalled = 0
				last = now_pos
		_release_walk()
		if not await _wait_still(host):
			printerr(
				(
					"tower capture: host still moving at %s after a walk leg toward %s"
					% [host.global_position, target]
				)
			)
			return false
		if absf(target - host.global_position[axis]) <= LEG_OK_PX:
			return true
	if absf(target - host.global_position[axis]) <= LEG_OK_PX:
		return true
	printerr(
		(
			"tower capture: walk leg ended at %s after %d corrections, want axis %d = %s"
			% [host.global_position, corrections, axis, target]
		)
	)
	return false


func _axis_action(axis: int, remaining: float) -> String:
	if axis == 0:
		return "ui_right" if remaining > 0.0 else "ui_left"
	return "ui_down" if remaining > 0.0 else "ui_up"


func _wait_still(host: CharacterBody2D) -> bool:
	for _i in STILL_FRAMES:
		if host.velocity.length() <= 8.0:
			return true
		await physics_frame
	return host.velocity.length() <= 20.0


func _launch_client(client_out: String, shot: String) -> int:
	if client_out == "":
		printerr("tower capture: VERIFY_EVIDENCE_DIR is unset")
		return -1
	var config := OS.get_environment("XDG_CONFIG_HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	var cache := OS.get_environment("XDG_CACHE_HOME")
	if config == "" or data == "" or cache == "":
		printerr("tower capture: XDG user dirs are unset; launch.sh sets them")
		return -1
	DirAccess.make_dir_recursive_absolute(config.path_join("client"))
	DirAccess.make_dir_recursive_absolute(data.path_join("client"))
	DirAccess.make_dir_recursive_absolute(cache.path_join("client"))
	var godot := OS.get_executable_path()
	var args := ""
	if DisplayServer.get_name() == "headless":
		args = "--headless "
	else:
		args = "--rendering-driver opengl3 "
	var cmd := (
		"export XDG_CONFIG_HOME='%s' XDG_DATA_HOME='%s' XDG_CACHE_HOME='%s'; exec '%s' %s--path '%s' --script '%s' -- --port=9786 --out='%s' --mode=drive --shot='%s'"
		% [
			config.path_join("client"),
			data.path_join("client"),
			cache.path_join("client"),
			godot,
			args,
			ProjectSettings.globalize_path("res://"),
			ProjectSettings.globalize_path("res://tests/tower_sync_probe.gd"),
			client_out,
			shot,
		]
	)
	return OS.create_process("/bin/bash", ["-c", cmd])


func _client(path: String) -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


func _tower() -> Dictionary:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var placed: Dictionary = map.placed_structures()
	var towers: Dictionary = map._structures.towers()
	for id in placed.keys():
		if str(placed[id]["name"]) == "tower_wood" and towers.has(id):
			return {"owner": int(placed[id]["owner"]), "flag": towers[id][0]}
	return {}


func _owner() -> int:
	var info := _tower()
	return int(info["owner"]) if not info.is_empty() else -1


func _flag() -> Vector2i:
	return _tower()["flag"]


func _stop_client(pid: int, client_out: String) -> void:
	if client_out != "":
		FileAccess.open(client_out + ".stop", FileAccess.WRITE).close()
	var until := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < until and OS.is_process_running(pid):
		await process_frame
	if OS.is_process_running(pid):
		OS.kill(pid)
