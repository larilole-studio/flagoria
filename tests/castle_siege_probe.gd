extends "res://tests/helpers/probe_base.gd"

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const CASTLE := Vector2i(18, 24)
const FLAG := CASTLE

var _saw_alert := false
var _paid := false
var _friendly_blocked := false
var _expired := false
var _notices: Array[String] = []


func _run() -> void:
	var host := has_option("--host")
	var main := await open_game(host)
	if main == null:
		quit(1)
		return
	var map: WorldMap = main.get_node("World/worldMap")
	var buildings: BuildingHealth = main.get_node("World/BuildingHealth")
	var alerts: BuildingAlerts = main.get_node("CanvasLayer1/BuildingAlerts")
	var sieges: Node = main.get_node("World/SiegeWindows")
	sieges.connect("notification_received", func(message: String) -> void: _notices.append(message))
	var flags: FlagsHeldPoints = main.get_node("FlagsHeldPoints")
	main.get_node("Discovery").set_physics_process(false)
	flags.set_physics_process(false)
	if host:
		var error := host_saved_game(
			main,
			option("--save"),
			func() -> String:
				Tuning.set_value(&"building_damage.sword", 10)
				map.replace_structures([["castle", 1, CASTLE, 0, 1, true]])
				return ""
		)
		if not error.is_empty():
			quit(1)
			return
		main.get_node("World/TowerGuns").set_physics_process(false)
		main.get_node("World/Mobs").set_physics_process(false)
		park_mobs(main)
		host_listening()
	else:
		main.get_node("PlayerSessions").key_path_override = option("--profile")
		main.get_node("%JoinName").text = option("--name")
		await join_game(main)
	var budget := WaitBudget.new(45000)
	var path := probe_out + ".siege"
	while game_active(main, budget):
		var me := local_player(main)
		_saw_alert = _saw_alert or alerts.alert_count() > 0
		if me != null and main.world_params != null:
			var command := (
				FileAccess.get_file_as_string(path).strip_edges()
				if FileAccess.file_exists(path)
				else ""
			)
			if command == "leave":
				main.quit_game()
				return
			me.set_physics_process(false)
			var at := FLAG + Vector2i(0, 6)
			var target_hp := int(command) if command.is_valid_int() else -1
			if target_hp >= 0:
				at = FLAG + Vector2i.DOWN
			elif command == "capture":
				at = FLAG + Vector2i.DOWN
			me.position = map.map_to_local(at)
			if target_hp >= 0:
				me.position.y += 4.0
			if host and command == "friendly" and not _friendly_blocked:
				_friendly_blocked = not buildings.host_damage(1, 10, 1)
			if host and command == "expire" and not _expired:
				root.get_node("DayNight").match_seconds += 1801.0
				_expired = true
			if host and command == "pay" and not _paid:
				LandScore.enabled = false
				flags.tick()
				LandScore.enabled = true
				_paid = true
			if not host and not has_option("--watch") and target_hp >= 0:
				if buildings.hp(1) > target_hp and not me.sword_active():
					var remote: Array = host_snapshot().get("peers", {}).get(str(me.name), [])
					if (
						remote.size() == 2
						and Vector2(remote[0], remote[1]).distance_to(me.position) <= 2
					):
						me.attack_toward("Up", -PI / 2.0)
		if snapshot_due(main):
			_write(main, buildings, map, me != null)
		await process_frame
	finish(main, _write.bind(main, buildings, map, false))


func _write(main: Node, buildings: BuildingHealth, map: WorldMap, present: bool) -> void:
	var placement := map.structure_placement_at(FLAG)
	var id: int = placement.get("id", 0)
	var land: LandScore = main.get_node("World/LandScore")
	var points: Points = main.get_node("Points")
	var owner: int = placement.get("owner", 0)
	var board: ScoreboardPanel = main.get_node("CanvasLayer1/ScoreboardPanel")
	var gate := map.get_cell_atlas_coords(1, FLAG)
	write_result(
		{
			"ready": present and id == 1 and map.is_drawn(FLAG),
			"peer": main.multiplayer.get_unique_id(),
			"owner": owner,
			"conquest_sites": points.conquest_sites(owner),
			"hp": buildings.hp(id),
			"gate": [gate.x, gate.y],
			"alert": _saw_alert,
			"friendly_blocked": _friendly_blocked,
			"siege_active": main.get_node("World/SiegeWindows").is_active(CASTLE),
			"siege_notices": _notices,
			"peers": peer_positions(main),
			"land": land.covered_counts(),
			"board": board.sorted_rows(),
		},
		true
	)
