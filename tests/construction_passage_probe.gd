extends "res://tests/helpers/probe_base.gd"
## Seed-11 construction session. Position setup uses the probe seam, passage uses movement input.

const Fixture := preload("res://tests/helpers/construction_fixture.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const WallBreak := preload("res://tests/wall_break_probe.gd")
const GatePassage := preload("res://tests/gate_passage_probe.gd")

var _phase := ""
var _error := ""


func _run() -> void:
	var host := has_option("--host")
	var main := await open_game(host)
	if main == null:
		quit(1)
		return
	if host:
		_error = host_saved_game(main, option("--save"))
		if not _error.is_empty():
			printerr(_error)
			quit(1)
			return
		park_mobs(main)
		host_listening()
	else:
		await join_game(main)
	var map: TileMap = main.get_node("World/worldMap")
	var deadline := Time.get_ticks_msec() + 55000
	while game_active(main, deadline):
		var me := local_player(main) as CharacterBody2D
		if me != null and main.world_params != null and _phase.is_empty():
			map.generate_chunk(map.map_to_local(Fixture.SHORE))
			map.generate_chunk(map.map_to_local(Fixture.FAR_SHORE))
			map.generate_chunk(map.map_to_local(Fixture.GATE))
			_phase = "ready"
		if snapshot_due(main):
			_report(main, map)
		var command_path := probe_out + ".act"
		if not _phase.is_empty() and FileAccess.file_exists(command_path):
			var action := FileAccess.get_file_as_string(command_path)
			DirAccess.remove_absolute(command_path)
			_error = await _act(action, main, map, me)
			_phase = action
		await process_frame
	finish(main, func() -> void: _report(main, map))


func _act(action: String, main: Node, map: TileMap, me: CharacterBody2D) -> String:
	var interaction: Interaction = main.get_node("World/Interaction")
	var requests: StructureRequests = main.get_node("World/StructureRequests")
	var ok := false
	match action:
		"start bridge":
			var inventory: Inventory = main.get_node("Inventory")
			inventory.add(Inventory.WOOD, 50)
			ok = (
				await _stand(main, map, me, Fixture.SHORE)
				and interaction.place_planks(Fixture.WEST_RUN)
			)
		"join bridge":
			ok = interaction.place_planks(Fixture.EAST_RUN)
		"add junction":
			ok = interaction.place_planks([Fixture.BRANCH])
		"remove branch":
			ok = requests.demolish(Fixture.BRANCH)
		"client crosses":
			ok = await _cross_bridge(map, me)
		"host crosses":
			ok = await _stand(main, map, me, Fixture.SHORE) and await _cross_bridge(map, me)
		"place tower":
			ok = (
				await _stand(main, map, me, Fixture.SOUTH)
				and requests.place(BuildCosts.TOWER, [Fixture.TOWER])
			)
		"place wall":
			ok = requests.place(BuildCosts.WALL_BLOCK, Fixture.WALLS)
		"toggle gate":
			ok = requests.toggle_wall_gate(Fixture.GATE)
		"cross gate":
			ok = await GatePassage.cross_gate(self, map, me, Fixture.GATE)
		"damage wall":
			ok = await _strike_wall(main, map, me, [2])
		"break wall":
			ok = await _strike_wall(main, map, me, [1, -1])
	return "" if ok else "could not " + action


func _strike_wall(main: Node, map: TileMap, me: CharacterBody2D, expected_hp: Array) -> bool:
	if not await _stand(main, map, me, Fixture.BREAK_WALL + Vector2i.DOWN):
		return false
	for hp: int in expected_hp:
		if (
			not await WallBreak.swing_wall(self, me, "Up", -PI / 2.0)
			or map.wall_hp(Fixture.BREAK_WALL) != hp
		):
			printerr(
				"sword strike: expected ", hp, " HP, observed ", map.wall_hp(Fixture.BREAK_WALL)
			)
			return false
	return true


func _stand(main: Node, map: TileMap, me: CharacterBody2D, cell: Vector2i) -> bool:
	var feet := me.get_node("CollisionShape2D") as Node2D
	var target := map.to_global(map.map_to_local(cell))
	me.global_position += target - feet.global_position
	me.velocity = Vector2.ZERO
	var id := str(main.multiplayer.get_unique_id())
	return (
		main.multiplayer.is_server()
		or await wait_for_state(
			func() -> bool: return host_sees_position(id, me.global_position), 5000
		)
	)


func _cross_bridge(map: TileMap, me: CharacterBody2D) -> bool:
	for cell: Vector2i in Fixture.WEST_RUN + Fixture.EAST_RUN + [Fixture.FAR_SHORE]:
		if not await Walk.walk(self, map, me, cell):
			return false
	return true


func _report(main: Node, map: TileMap) -> void:
	var cells := {}
	for child in main.get_node("World").get_children():
		if child is CharacterBody2D and str(child.name).is_valid_int():
			var feet := child.get_node("CollisionShape2D") as Node2D
			cells[str(child.name)] = WorldSave.cell_key(
				map.local_to_map(map.to_local(feet.global_position))
			)
	write_result(
		{
			"id": str(main.multiplayer.get_unique_id()),
			"phase": _phase,
			"error": _error,
			"bridge": Fixture.bridge_tiles(map) if not _phase.is_empty() else [],
			"walls": Fixture.wall_tiles(map) if not _phase.is_empty() else [],
			"tower": not map.structure_placement_at(Fixture.TOWER).is_empty(),
			"cells": cells,
			"peers": peer_positions(main),
		},
		true
	)
