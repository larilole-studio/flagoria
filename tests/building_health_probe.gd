extends "res://tests/helpers/probe_base.gd"
## Fixed tower and attack positions. Commands run only after the test sees both replicas.

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const TOWER := Vector2i(-2, -32)
const HOST_MARK := Vector2(88, -472)
const CLIENT_MARK := Vector2(-24, -488)
const RAID_HOST_MARK := Vector2(152, -472)
const RAID_CLIENT_MARK := Vector2(-24, -336)
const RAIDER := "tower_raid_probe"

var _command := ""
var _client_write_refused := false
var _raid := false
var _raid_cracked := false
var _captured: Dictionary = {}


func _run() -> void:
	var host := has_option("--host")
	var watch := has_option("--watch")
	_raid = has_option("--raid")
	var main := await open_game(host)
	if main == null:
		quit(1)
		return
	var map: WorldMap = main.get_node("World/worldMap")
	var buildings: BuildingHealth = main.get_node("World/BuildingHealth")
	if _raid:
		buildings.building_damaged.connect(
			func(_id: int, _owner: int, hp: int) -> void: _raid_cracked = _raid_cracked or hp == 1
		)
	main.get_node("CanvasLayer2/MainMenu").hide()
	if host:
		var error := host_saved_game(
			main,
			option("--save"),
			func() -> String:
				Tuning.set_value(&"building_hp.tower_wood", 3)
				var tower := StructurePlacer.load_named("tower_wood")
				if map.place_structure(tower, TOWER, 1) <= 0:
					return "tower health fixture does not fit land"
				return ""
		)
		if not error.is_empty():
			printerr(error)
			quit(1)
			return
		main.get_node("World/TowerCapture").set_physics_process(false)
		main.get_node("World/TowerGuns").set_physics_process(false)
		main.get_node("World/Mobs").clear_mobs()
		if _raid:
			main.get_node("World/Mobs").set_physics_process(false)
			main.get_node("World/RaidDirector").set_physics_process(false)
		host_listening()
	else:
		await join_game(main)
	var budget := WaitBudget.new(45000)
	while game_active(main, budget):
		var me := local_player(main)
		var ready: bool = main.world_params != null and me != null
		if ready and not watch:
			me.set_physics_process(false)
			if host:
				me.position = RAID_HOST_MARK if _raid else HOST_MARK
			else:
				me.position = RAID_CLIENT_MARK if _raid else CLIENT_MARK
			var path := probe_out + ".attack"
			var command := (
				FileAccess.get_file_as_string(path).strip_edges()
				if FileAccess.file_exists(path)
				else ""
			)
			if command != _command:
				_command = command
				_attack(main, me, buildings, map)
		if snapshot_due(main):
			_write(main, buildings, map, ready)
		await process_frame
	finish(main, _write.bind(main, buildings, map, false))


func _attack(main: Node, me: Node2D, buildings: BuildingHealth, map: WorldMap) -> void:
	var id := int(map.structure_placement_at(TOWER).get("id", 0))
	match _command:
		"raid":
			_start_raid(main, map, id)
		"sword":
			_client_write_refused = not buildings.host_damage(
				id, 100, main.multiplayer.get_unique_id()
			)
			me.attack_toward("Up", -PI / 2.0)
		"bomb":
			var wheel: ToolWheel = main.get_node("CanvasLayer1/ToolWheel")
			wheel.select(ToolWheel.Tool.BOMB)
			var target := map.to_global(map.map_to_local(TOWER))
			me.attack_toward("", NAN, target - me.to_global(AttackAim.ORIGIN))


func _start_raid(main: Node, map: WorldMap, id: int) -> void:
	if not main.multiplayer.is_server() or id <= 0:
		return
	var mobs: MobSpawner = main.get_node("World/Mobs")
	var flag := TOWER + Vector2i.UP
	var centre := map.to_global(map.map_to_local(flag))
	var space := map.get_world_2d().direct_space_state
	var at := Vector2.INF
	for direction: Vector2 in [Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.RIGHT]:
		var target := centre + direction * 32.0
		if (
			target.distance_to(RAID_HOST_MARK) <= 112.0
			or target.distance_to(RAID_CLIENT_MARK) <= 112.0
		):
			continue
		if (
			WorldCellQueries.position_on_land(map, target, false)
			and AttackAim.clear_shot(space, centre + direction * TowerGuns.LOS_LEAD, target)
		):
			at = target
			break
	if not at.is_finite():
		printerr("tower raid probe: no clear firing lane")
		return
	var raider := mobs.spawn_on_land(
		{"name": RAIDER, "type": MobCatalog.SLIME, "pos": mobs.to_local(at), "seed": 11}
	)
	if raider != null:
		raider.hp = 8
		raider.assign_raid(flag, id)
		main.get_node("World/TowerGuns").set_physics_process(true)


func _write(main: Node, buildings: BuildingHealth, map: WorldMap, ready: bool) -> void:
	var placement := map.structure_placement_at(TOWER)
	var clear := true
	for y in range(-2, 1):
		for x in range(-1, 2):
			if not map.structure_placement_at(TOWER + Vector2i(x, y)).is_empty():
				clear = false
	var raider := main.get_node_or_null("World/Mobs/" + RAIDER) as Mob
	var hp := buildings.hp(placement.get("id", 0)) if not placement.is_empty() else -1
	if ready and raider != null and (hp == 1 or hp == -1):
		_capture_raid(hp)
	write_result(
		{
			"ready": ready,
			"id": str(main.multiplayer.get_unique_id()),
			"peers": peer_positions(main),
			"hp": hp,
			"footprint_clear": clear,
			"client_write_refused": _client_write_refused,
			"raider_hp": raider.hp if raider != null else -1,
			"raid_cracked": _raid_cracked,
			"errors": _errors.snapshot(),
		}
	)


func _capture_raid(hp: int) -> void:
	var output := OS.get_environment("FLAGORIA_TOWER_RAID_SHOTS")
	if output.is_empty() or DisplayServer.get_name() == "headless" or _captured.has(hp):
		return
	_captured[hp] = true
	var peer := "host" if has_option("--host") else "client"
	var stage := "cracked" if hp == 1 else "cleared"
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join("%s-%s.png" % [peer, stage]))
