extends "res://tests/helpers/probe_base.gd"
## Seed 11 tower and attack positions. Commands run after both replicas settle.

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const TOWER := Vector2i(-7, -26)
const HOST_CELL := TOWER + Vector2i(7, 2)
const CLIENT_CELL := TOWER + Vector2i.DOWN
const RAID_CLIENT_CELL := TOWER + Vector2i(0, 7)
const INVALID_CELL := Vector2i(-15, -17)
const VOID_POSITION_SENT := 23
const RAIDER := "tower_raid_probe"

var _command := ""
var _client_write_refused := false
var _raid := false
var _raid_cracked := false
var _captured: Dictionary = {}
var _order_refused := false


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
				if map.replace_structures([["tower_wood", 1, TOWER]]) != 1:
					return "tower footprint is off land"
				return ""
		)
		if not error.is_empty():
			quit(1)
			return
		main.get_node("World/TowerCapture").set_physics_process(false)
		main.get_node("World/TowerGuns").set_physics_process(false)
		park_mobs(main)
		if _raid:
			main.get_node("World/Mobs").set_physics_process(false)
			main.get_node("World/RaidDirector").set_physics_process(false)
		host_listening()
	else:
		await join_game(main)
	var soldiers: SoldierRequests = main.get_node("World/Soldiers")
	soldiers.map_order_result.connect(
		func(sequence: int, accepted: bool) -> void:
			_order_refused = sequence == VOID_POSITION_SENT and not accepted
	)
	var deadline := Time.get_ticks_msec() + 60000
	while game_active(main, deadline):
		var me := local_player(main)
		var ready: bool = main.world_params != null and me != null
		if ready and not watch:
			me.set_physics_process(false)
			var mark := HOST_CELL if host else (RAID_CLIENT_CELL if _raid else CLIENT_CELL)
			if not WorldCellQueries.is_standable(map, mark):
				printerr("tower probe: hero mark is off land ", mark)
				quit(1)
				return
			var path := probe_out + ".attack"
			var command := (
				FileAccess.get_file_as_string(path).strip_edges()
				if FileAccess.file_exists(path)
				else ""
			)
			if command in ["shore", "void"]:
				var shore: Variant = WorldCellQueries.nearest_land(map, INVALID_CELL)
				if shore == null or not map.is_open_sea(INVALID_CELL) or shore == INVALID_CELL:
					printerr("tower probe: no land beside the void request")
					quit(1)
					return
				mark = INVALID_CELL if command == "void" else shore
			me.position = map.map_to_local(mark)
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
		"void":
			var requests: StructureRequests = main.get_node("World/StructureRequests")
			requests.request_place.rpc_id(1, String(BuildCosts.TOWER), [INVALID_CELL])
			var soldiers: SoldierRequests = main.get_node("World/Soldiers")
			soldiers.request_move.rpc_id(
				1, PackedStringArray(), me.position, "move", VOID_POSITION_SENT
			)
			me.owner_respawns = VOID_POSITION_SENT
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
		if not WorldCellQueries.valid_position(map, map.to_local(target)):
			continue
		if (
			target.distance_to(map.map_to_local(HOST_CELL)) <= 80.0
			or target.distance_to(map.map_to_local(RAID_CLIENT_CELL)) <= 80.0
		):
			continue
		if AttackAim.clear_shot(space, centre + direction * TowerGuns.LOS_LEAD, target):
			at = target
			break
	if not at.is_finite():
		printerr("tower raid probe: no clear firing lane")
		return
	var raider := (
		mobs.spawn_unit(
			{"name": RAIDER, "type": MobCatalog.SLIME, "pos": mobs.to_local(at), "seed": 11}
		)
		as Mob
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
	var void_position_refused := false
	var client_at_shore := false
	var shore: Variant = WorldCellQueries.nearest_land(map, INVALID_CELL) if ready else null
	for peer in main.get_node("World").get_children():
		if not peer is CharacterBody2D or str(peer.name) == "1":
			continue
		if shore != null and peer.position == map.map_to_local(shore):
			client_at_shore = true
		if peer.get("owner_respawns") == VOID_POSITION_SENT:
			void_position_refused = WorldCellQueries.valid_position(map, peer.position)
	if ready and raider != null and (hp == 1 or hp == -1):
		_capture_raid(hp)
	write_result(
		{
			"ready": ready,
			"id": str(main.multiplayer.get_unique_id()),
			"peers": peer_positions(main),
			"client_at_shore": client_at_shore,
			"void_position_refused": void_position_refused,
			"void_empty": map.structure_placement_at(INVALID_CELL).is_empty(),
			"order_refused": _order_refused,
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
