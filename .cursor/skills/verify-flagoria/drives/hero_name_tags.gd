## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const PROBE := "res://tests/late_join_probe.gd"
const PlayerProfile := preload("res://Scripts/shell/player_profile.gd")

var _pids: Array[int] = []


func run() -> void:
	root.size = Vector2i(960, 540)
	var socket := UDPServer.new()
	if socket.listen(0, "127.0.0.1") != OK:
		done(false)
		return
	var port := socket.get_local_port()
	socket.stop()
	var dir := "user://name-tags-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	var scout := dir.path_join("scout.json")
	OS.set_environment("FLAGORIA_SERVER_REQUIRE_INVITE", "0")
	OS.set_environment("FLAGORIA_SERVER_PASSWORD", "")
	_spawn(port, dir.path_join("host.json"), ["--dedicated", "--pvp"])
	_spawn(port, scout, ["--name=Scout", "--appearance=teal,cross"])
	var ok := await _capture(port, scout)
	for pid in _pids:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
	done(ok)


func _capture(port: int, scout: String) -> bool:
	step("join the dedicated server after Scout")
	if not await wait_until(
		func() -> bool:
			if not FileAccess.file_exists(scout):
				return false
			var json := JSON.new()
			if json.parse(FileAccess.get_file_as_string(scout)) != OK:
				return false
			var state: Variant = json.data
			return state is Dictionary and not state.get("players", {}).is_empty(),
		START_TIMEOUT_S
	):
		return false
	var profile := PlayerProfile.new()
	profile.set_username("Pathfinder")
	profile.set_appearance({"color": "gold", "emblem": "crown"})
	if not await _join_from_menu(port):
		return false
	if not await wait_until(func() -> bool: return _names() == ["Pathfinder", "Scout"], 10.0):
		return false

	step("move apart and capture both heroes at default zoom")
	await hold("ui_right", 36)
	await snapshot("default")
	var camera := hero().get_node("Camera2D") as Camera2D
	var zoom := camera.zoom.x
	var a := Vector2(root.size) * Vector2(0.35, 0.53)
	var b := Vector2(root.size) * Vector2(0.55, 0.53)
	step("pinch out and capture both heroes at the closer zoom")
	await _touch(0, a, true)
	await _touch(1, b, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = b + Vector2(root.size.x * 0.15, 0)
	drag.relative = drag.position - b
	Input.parse_input_event(drag)
	await process_frame
	await _touch(0, a, false)
	await _touch(1, drag.position, false)
	if not await wait_until(
		func() -> bool:
			return (
				camera.zoom.x > zoom
				and is_equal_approx(camera.get_canvas_transform().get_scale().x, camera.zoom.x)
			),
		3.0
	):
		return false
	await snapshot("pinch")
	return _names() == ["Pathfinder", "Scout"]


func _names() -> Array[String]:
	var names: Array[String] = []
	for player in current_scene.get_node("World").get_children():
		var label := player.get_node_or_null("NameTag/Username") as Label
		if label != null and label.is_visible_in_tree():
			names.append(label.text)
	names.sort()
	return names


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame


func _spawn(port: int, out: String, extra: Array) -> void:
	(
		_pids
		. append(
			(
				OS
				. create_process(
					OS.get_executable_path(),
					(
						[
							"--headless",
							"--path",
							ProjectSettings.globalize_path("res://"),
							"--script",
							PROBE,
							"--",
							"--port=%d" % port,
							"--out=" + ProjectSettings.globalize_path(out),
							"--profile=" + ProjectSettings.globalize_path(out + ".key"),
						]
						+ extra
					)
				)
			)
		)
	)
