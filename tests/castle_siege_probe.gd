extends "res://tests/helpers/probe_base.gd"

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const CASTLE := Vector2i(-11, -29)
const FLAG := CASTLE + Vector2i.UP


func _run() -> void:
	var host := has_option("--host")
	var main := await open_game(host)
	if main == null:
		quit(1)
		return
	var map: WorldMap = main.get_node("World/worldMap")
	var buildings: BuildingHealth = main.get_node("World/BuildingHealth")
	if host:
		var error := host_saved_game(
			main,
			option("--save"),
			func() -> String:
				if map.replace_structures([["castle", 1, CASTLE, 0, 1, true]]) != 1:
					return "siege castle footprint is off land"
				return ""
		)
		if not error.is_empty():
			quit(1)
			return
		main.get_node("World/TowerGuns").set_physics_process(false)
		park_mobs(main)
		host_listening()
	else:
		await join_game(main)
	var deadline := Time.get_ticks_msec() + 40000
	var last_command := ""
	while game_active(main, deadline):
		var me := local_player(main)
		if me != null and main.world_params != null:
			var path := probe_out + ".siege"
			var command := (
				FileAccess.get_file_as_string(path).strip_edges()
				if FileAccess.file_exists(path)
				else ""
			)
			var mark := FLAG if command == "capture" else FLAG + Vector2i(0, 6)
			if not WorldCellQueries.is_standable(map, mark):
				printerr("siege probe: hero mark is off land ", mark)
				quit(1)
				return
			me.set_physics_process(false)
			me.position = map.map_to_local(mark)
			if host and command == "breach" and last_command != command:
				buildings.host_damage(1, 60, 2)
			last_command = command
		if snapshot_due(main):
			_write(main, buildings, map, me != null)
		await process_frame
	finish(main, _write.bind(main, buildings, map, false))


func _write(main: Node, buildings: BuildingHealth, map: WorldMap, present: bool) -> void:
	var placement := map.structure_placement_at(FLAG)
	var id: int = placement.get("id", 0)
	write_result(
		{
			"ready": present and id == 1 and map.is_drawn(FLAG),
			"peer": main.multiplayer.get_unique_id(),
			"owner": placement.get("owner", 0),
			"hp": buildings.hp(id),
			"dropped": map.is_drawn(FLAG) and map.get_cell_source_id(1, FLAG) == -1,
			"errors": _errors.snapshot(),
		}
	)
