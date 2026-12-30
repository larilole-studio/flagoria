## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11
## A client closes a wall loop around a tower. Snapshots: wall-tool,
## host-city. The client writes client-city.png in the same evidence dir.

const FixtureCredit := preload("res://tests/helpers/fixture_credit.gd")

const CLIENT_JOIN_S := 40.0
const CLIENT_SHOT_S := 25.0

var _reported_peers: Dictionary = {}


func run() -> void:
	step("start")
	if not await start_game() or not _listen_for_fixture_players(9786):
		return
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	var evidence := OS.get_environment("VERIFY_EVIDENCE_DIR")
	if not evidence.is_empty():
		process_frame.connect(FixtureCredit.apply_pending.bind(current_scene, evidence))
	var client_out := evidence.path_join("client.json") if evidence != "" else ""
	var shot := evidence.path_join("client-city.png") if evidence != "" else ""
	step("client-join")
	var pid := _launch_client(client_out, shot)
	if pid <= 0:
		printerr("walls cities: the client process did not start")
		done(false)
		return
	if not await wait_until(_client_ready.bind(client_out), CLIENT_JOIN_S):
		printerr("walls cities: the client did not join: %s" % _client(client_out))
		await _stop_client(pid, client_out)
		done(false)
		return
	step("wall-tool")
	await toggle_mode()
	var it: Node = current_scene.get_node(INTERACTION)
	if not await wait_until(func() -> bool: return it.mode == 1, 2.0):
		printerr("walls cities: interact mode did not open")
		await _stop_client(pid, client_out)
		done(false)
		return
	await click("CanvasLayer1/BuildingsButton")
	var radial: RadialMenu = current_scene.get_node(BuildPlacement.RADIAL_PATH)
	if not radial.visible or radial.option_count() != 8:
		printerr("walls cities: the Wall tool was not visible with a peer connected")
		await _stop_client(pid, client_out)
		done(false)
		return
	await snapshot("wall-tool")
	await tap_key(KEY_ESCAPE)
	if radial.visible:
		printerr("walls cities: the Building picker did not close")
		await _stop_client(pid, client_out)
		done(false)
		return
	step("city")
	if not await wait_until(func() -> bool: return _city_ready(client_out), CLIENT_JOIN_S):
		printerr("walls cities: the client did not close a city: %s" % _client(client_out))
		await _stop_client(pid, client_out)
		done(false)
		return
	var tower := int(_client(client_out)["tower_id"])
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var anchor: Vector2i = map.placed_structures()[tower]["anchor"]
	var flag: Vector2i = ConstructionPlacer.new(map).flag_for(BuildCosts.TOWER, anchor, 0)
	hero().global_position = map.to_global(map.map_to_local(flag))
	var shown := Time.get_ticks_msec()
	if not await wait_until(func() -> bool: return Time.get_ticks_msec() > shown + 400, 2.0):
		await _stop_client(pid, client_out)
		done(false)
		return
	await snapshot("host-city")
	step("client-view")
	if (
		shot != ""
		and not await wait_until(
			func() -> bool: return _client(client_out).get("shot", false), CLIENT_SHOT_S
		)
	):
		printerr("walls cities: the client did not save its view: %s" % _client(client_out))
		await _stop_client(pid, client_out)
		done(false)
		return
	await _stop_client(pid, client_out)
	done(true)


func _client_ready(path: String) -> bool:
	## Publish the host's replica positions while the client stages its build.
	var peers := {}
	for id in get_multiplayer().get_peers():
		var body := current_scene.get_node_or_null("World/%d" % id) as Node2D
		if body != null:
			peers[str(id)] = [body.global_position.x, body.global_position.y]
	if peers != _reported_peers:
		var out := path.get_base_dir().path_join("p0.json")
		var temporary := out + ".tmp"
		var file := FileAccess.open(temporary, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify({"peers": peers}))
			file.close()
			if DirAccess.rename_absolute(temporary, out) == OK:
				_reported_peers = peers
	return _client(path).get("ready", false)


func _city_ready(path: String) -> bool:
	var info := _client(path)
	var tower := int(info.get("tower_id", -1))
	var owner := int(info.get("id", 0))
	if tower <= 0 or owner <= 0 or str(info.get("place_error", "")) != "":
		return false
	var cities: Cities = current_scene.get_node("World/Cities")
	for row in info.get("cities", []):
		if int(row[0]) == tower and int(row[1]) == owner and cities.owner_of(tower) == owner:
			return true
	return false


func _launch_client(client_out: String, shot: String) -> int:
	if client_out == "":
		printerr("walls cities: VERIFY_EVIDENCE_DIR is unset")
		return -1
	var config := OS.get_environment("XDG_CONFIG_HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	var cache := OS.get_environment("XDG_CACHE_HOME")
	if config == "" or data == "" or cache == "":
		printerr("walls cities: XDG user dirs are unset; launch.sh sets them")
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
			ProjectSettings.globalize_path("res://tests/wall_sync_probe.gd"),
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


func _stop_client(pid: int, client_out: String) -> void:
	if client_out != "":
		FileAccess.open(client_out + ".stop", FileAccess.WRITE).close()
	var until := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < until and OS.is_process_running(pid):
		await process_frame
	if OS.is_process_running(pid):
		OS.kill(pid)
