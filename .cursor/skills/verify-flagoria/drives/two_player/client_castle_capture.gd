## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/drives/points_scoreboard.gd"
## Host and Join halves of the client siege and scoreboard drive. Launch them
## with the same empty FLAGORIA_CASTLE_DRIVE_SYNC directory and distinct roles.

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const TuningDrive := preload("res://.cursor/skills/verify-flagoria/drives/tuning_panel.gd")
const PORT := 28930

var _map: TileMap
var _health: BuildingHealth
var _anchor: Vector2i
var _id: int


func run() -> void:
	var role := OS.get_environment("FLAGORIA_CASTLE_DRIVE_ROLE")
	var sync := OS.get_environment("FLAGORIA_CASTLE_DRIVE_SYNC")
	if sync.is_empty() or not DirAccess.dir_exists_absolute(sync) or role not in ["host", "client"]:
		_fail("set FLAGORIA_CASTLE_DRIVE_ROLE and FLAGORIA_CASTLE_DRIVE_SYNC")
		return
	var hosting := role == "host"
	var ready_file := sync.path_join("893-host-ready")
	if (
		not hosting
		and not await wait_until(func() -> bool: return FileAccess.file_exists(ready_file), 30.0)
	):
		_fail("host did not move aside")
		return
	var started := await start_game(PORT) if hosting else await _join_from_menu(PORT)
	if not started:
		return
	_map = current_scene.get_node(WORLD_MAP)
	_health = current_scene.get_node("World/BuildingHealth")
	if not await wait_until(_find_castle, 10.0):
		_fail("the host starting castle is missing")
		return
	var scores_file := sync.path_join("893-host-scores.json")
	if hosting:
		done(await _host_scores(ready_file, scores_file))
	else:
		done(await _client_scores(scores_file))


func _host_scores(ready_file: String, scores_file: String) -> bool:
	step("owner raises sword damage through Tuning")
	if not await _tune_sword():
		printerr("client siege: could not set sword damage to 10")
		return false
	if not await _observe_siege(ready_file):
		printerr("host did not observe the siege and capture")
		return false
	var file := FileAccess.open(scores_file, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(_score_rows()))
	file.close()
	return await wait_until(
		func() -> bool: return FileAccess.file_exists(scores_file + ".seen"), 20.0
	)


func _client_scores(scores_file: String) -> bool:
	if not await _attack_and_capture() or not await open_scores():
		printerr("client failed to capture or open Scores")
		return false
	await snapshot("client-scoreboard")
	var agreed := await wait_until(
		func() -> bool:
			return (
				FileAccess.file_exists(scores_file)
				and FileAccess.get_file_as_string(scores_file) == JSON.stringify(_score_rows())
			),
		15.0
	)
	if not agreed:
		printerr(
			"client scoreboard rows: ",
			_score_rows(),
			", host: ",
			FileAccess.get_file_as_string(scores_file)
		)
		return false
	var seen := FileAccess.open(scores_file + ".seen", FileAccess.WRITE)
	if seen == null:
		return false
	seen.close()
	return true


func _find_castle() -> bool:
	for entry: Dictionary in _map.placed_structures().values():
		if entry["owner"] == 1 and entry.get("start_castle", false):
			_anchor = entry["anchor"]
			_id = _map.structure_placement_at(_anchor)["id"]
			return true
	return false


func _observe_siege(ready_file: String) -> bool:
	step("owner steps out of capture range")
	# Stay close enough to see the gate and flag while the joiner approaches.
	var moved := false
	for offset: Vector2i in [Vector2i(2, 1), Vector2i(-2, 1), Vector2i(0, 3)]:
		if await _walk_to(_anchor + offset):
			moved = true
			break
	if not moved:
		return false
	var ready := FileAccess.open(ready_file, FileAccess.WRITE)
	if ready == null:
		return false
	ready.close()
	var alerts: BuildingAlerts = current_scene.get_node("CanvasLayer1/BuildingAlerts")
	if not await wait_until(
		func() -> bool:
			return (
				alerts.alert_count() > 0
				and _health.hp(_id) < _health.max_hp(_id)
				and _notice_visible("Siege started at your home castle.")
			),
		45.0
	):
		return false
	await snapshot("host-under-attack")
	if not await wait_until(
		func() -> bool: return _captured() and _notice_visible("Siege ended at your home castle."),
		100.0
	):
		return false
	await snapshot("host-captured")
	if not await open_scores():
		return false
	await snapshot("host-scoreboard")
	return true


func _tune_sword() -> bool:
	await _touch_control(MENU_BUTTON)
	await _touch_control(ADMIN_BUTTON)
	await _touch_control(TuningDrive.TUNING_BUTTON)
	await _touch_control(TuningDrive.TABS + "Economy")
	await _touch_control(TuningDrive.TABS + "Unitsandcombat")
	await _touch_control(TuningDrive.COMBAT + "Buildings")
	var scroll: ScrollContainer = current_scene.get_node(TuningDrive.SCROLL)
	var increase := TuningDrive.ROWS + "/building_damage_sword/Increase"
	var button := current_scene.get_node_or_null(increase) as Button
	if button == null:
		await snapshot("tuning-missing")
		return false
	for _i in 4:
		if scroll.get_global_rect().has_point(button.get_global_rect().get_center()):
			break
		var start := to_window(scroll, scroll.size * Vector2(0.5, 0.85))
		var end := to_window(scroll, scroll.size * Vector2(0.5, 0.15))
		await BuildDrag.drag_touch(self, start, end)
	for _i in 9:
		await _touch_control(increase)
	if int(Tuning.value(&"building_damage.sword")) != 10:
		await snapshot("tuning-missed")
		return false
	await _touch_control(TuningDrive.HEADER + "/Close")
	await _touch_control(ADMIN_PAGE + "/Back")
	await _touch_control(TuningDrive.MENU_ROWS + "/Resume")
	return true


func _touch_control(path: String) -> void:
	var control: Control = current_scene.get_node(path)
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = to_window(control, control.size / 2.0)
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func _attack_and_capture() -> bool:
	step("joiner approaches the host gate and attacks")
	if (
		not await _walk_to(_anchor + Vector2i.DOWN)
		or not await wait_until(func() -> bool: return _map.is_drawn(_anchor), 8.0)
	):
		return false
	await tap_key(KEY_1)
	await snapshot("client-before-breach")
	var attack: Node = current_scene.get_node("CanvasLayer1/TouchScreenButton")
	var press := root.get_final_transform() * Vector2(attack.aim_center())
	var aim := to_window(_map, _map.map_to_local(_anchor)) - to_window(hero(), AttackAim.ORIGIN)
	var alerts: BuildingAlerts = current_scene.get_node("CanvasLayer1/BuildingAlerts")
	var misses := 0
	while _health.hp(_id) > 0 and misses < 3 and not hero().health.is_dead():
		var before := _health.hp(_id)
		await BuildDrag.drag_touch(self, press, press + aim.normalized() * 40.0)
		var landed := await wait_until(func() -> bool: return _health.hp(_id) < before, 1.0)
		misses = 0 if landed else misses + 1
		if landed and before == _health.max_hp(_id):
			var start_notice := "Siege started at home castle (%d, %d)." % [_anchor.x, _anchor.y]
			if not await wait_until(_notice_visible.bind(start_notice), 2.0):
				return false
			await snapshot("client-siege-started")
		if (
			alerts.alert_count() > 0
			or not await wait_until(func() -> bool: return not hero().sword_active(), 3.0)
		):
			printerr("client siege: unexpected building alert or sword did not settle")
			return false
	if _health.hp(_id) != 0:
		printerr(
			"client siege: stopped at HP ", _health.hp(_id), ", dead=", hero().health.is_dead()
		)
		return false
	await snapshot("client-flag-dropped")
	step("joiner stands at the lowered flag until capture")
	var end_notice := "Siege ended at home castle (%d, %d)." % [_anchor.x, _anchor.y]
	if not await wait_until(
		func() -> bool: return _captured() and _notice_visible(end_notice), 10.0
	):
		return false
	await physics_frame
	await process_frame
	await snapshot("client-captured")
	return alerts.alert_count() == 0


func _notice_visible(message: String) -> bool:
	var notice: Label = current_scene.get_node("CanvasLayer1/SiegeNotification")
	for path in ["CanvasLayer1/ScoreboardButton", "CanvasLayer1/BuildingAlerts"]:
		var hud: Control = current_scene.get_node(path)
		if hud.is_visible_in_tree() and hud.get_global_rect().intersects(notice.get_global_rect()):
			return false
	return notice.is_visible_in_tree() and notice.text == message


func _captured() -> bool:
	var owner := int(_map.structure_placement_at(_anchor).get("owner", 0))
	var land: LandScore = current_scene.get_node("World/LandScore")
	var pts: Points = current_scene.get_node("Points")
	return (
		owner > 1
		and _health.hp(_id) == _health.max_hp(_id)
		and land.covered_of(1) == 0
		and land.covered_of(owner) >= 30
		and pts.total_of(owner) >= 30
	)


func _walk_to(cell: Vector2i) -> bool:
	var feet := hero().get_node("CollisionShape2D") as CollisionShape2D
	var here := _map.local_to_map(_map.to_local(feet.global_position))
	var path := Walk.route(_map, here, cell, int(str(hero().name)))
	if path.is_empty():
		printerr("client siege: no route from ", here, " to ", cell)
		return false
	for waypoint in path:
		if not await Walk.walk(self, _map, hero(), waypoint):
			return false
	return true


func _score_rows() -> Array:
	var panel: ScoreboardPanel = current_scene.get_node(SCOREBOARD)
	return panel.sorted_rows()
