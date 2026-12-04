extends "res://tests/helpers/probe_base.gd"
## The host stages gameplay after the first peer is ready. The late peer reads
## its state only after the join clock and a reliable round trip have arrived.

const Digest := preload("res://tests/helpers/late_join_digest.gd")
const WAIT_MS := 10000

var world_map: TileMap
var builder: Node2D
var requests: StructureRequests
var interaction: Interaction


func _run() -> void:
	var hosting := has_option("--host")
	var main := await open_game(hosting)
	if main == null:
		quit(1)
		return
	install_round_trip(main)
	main.get_node("CanvasLayer2/MainMenu").hide()
	if hosting:
		await host_session(main)
	else:
		await join_session(main)
	await wait_for_state(func() -> bool: return FileAccess.file_exists(probe_out + ".stop"), 30000)
	quit()


func host_session(main: Node) -> void:
	root.get_node("GameSettings").set_mob_rate(0.0, false)
	if not host_saved_game(main, option("--save")).is_empty():
		write_result({"stage": "listen"})
		return
	host_listening()
	var first_out := probe_out.get_base_dir().path_join("p1.json")
	if not await wait_for_state(
		func() -> bool: return HostListen.read_probe_result(first_out).get("joined", false), WAIT_MS
	):
		write_result({"stage": "first peer"})
		return
	var error := stage_features(main)
	if not error.is_empty():
		write_result({"stage": error}, true)
		return
	write_result({"stage": "ready"})
	if await wait_for_peers(main, 2, WAIT_MS):
		publish_state(main)


func join_session(main: Node) -> void:
	if has_option("--late"):
		# Hold the replica's map clock so the cut ages are captured at join.
		main.get_node("World/worldMap").set_process(false)
	await join_game(main)
	if (
		not await wait_for_state(
			func() -> bool:
				return main.world_params != null and local_player(main) != null and clock().synced,
			WAIT_MS
		)
		or not await wait_for_round_trip(main)
	):
		write_result({"error": "join did not settle"}, true)
		return
	if has_option("--late"):
		publish_state(main)
	else:
		write_result({"joined": true}, true)


func stage_features(main: Node) -> String:
	world_map = main.get_node("World/worldMap")
	builder = local_player(main)
	requests = main.get_node("World/StructureRequests")
	interaction = main.get_node("World/Interaction")
	for path in ["TowerCapture", "Soldiers", "TowerGuns", "Mobs"]:
		main.get_node("World/" + path).set_physics_process(false)
	world_map.set_process(false)

	var inventory: Inventory = main.get_node("Inventory")
	inventory.add(Inventory.WOOD, 500)
	inventory.add(Inventory.STONE, 500)
	var build_error := stage_construction(main)
	if not build_error.is_empty():
		return build_error

	var wood := inventory.count_of(Inventory.WOOD)
	var stone := inventory.count_of(Inventory.STONE)
	world_map.mine_production.advance(60.0)
	world_map.sawmill_production.advance(60.0)
	if inventory.count_of(Inventory.WOOD) <= wood or inventory.count_of(Inventory.STONE) <= stone:
		return "production delivery"
	if not stage_cuts():
		return "tree or bush cut"
	var player_health: PlayerHealth = builder.health
	if not player_health.take_damage(1):
		return "player health"
	var origin: Vector2i = world_map.resolve_player_spawn()
	var buildings: GeneratedBuildings = main.get_node("World/GeneratedBuildings")
	var generated_site := find_cell(
		func(cell: Vector2i) -> bool:
			return WorldCellQueries.is_buildable_area(world_map, Rect2i(cell, Vector2i(6, 6))),
		origin + Vector2i(12, 2)
	)
	if generated_site == Vector2i.MAX or not buildings.generate(generated_site, 6, 6, 11, 0):
		return "generated building"
	Tuning.set_value(&"building.castle_wood", 39)
	return "" if clock().seek_phase("night") else "night clock"


func stage_cuts() -> bool:
	var tree := find_cell(func(cell: Vector2i) -> bool: return world_map.has_tree(cell, true))
	var bush := find_cell(
		func(cell: Vector2i) -> bool: return world_map.predict_cell(cell)[1] == TileCatalog.BUSH
	)
	for cell in [tree, bush]:
		if cell == Vector2i.MAX or interaction.host_cut(cell) == null:
			return false
	# Keep a nonzero, deterministic age in the snapshot.
	world_map.play_time += 5.0
	return true


func stage_construction(main: Node) -> String:
	for kind in [
		BuildCosts.TOWER,
		BuildCosts.WALL_BLOCK,
		BuildCosts.PLANK,
		BuildCosts.MINE,
		BuildCosts.SAWMILL,
		BuildCosts.BARRACKS,
	]:
		var cell := place(kind)
		if cell == Vector2i.MAX:
			return "placement " + kind
		if (
			kind == BuildCosts.TOWER
			and not exercise_tower(main, main.get_node("World/TowerCapture"), cell)
		):
			return "tower health or flag capture"
		if kind == BuildCosts.WALL_BLOCK and not requests.host_damage_wall(cell):
			return "wall damage"
		if kind == BuildCosts.BARRACKS and not train_soldier(main.get_node("World/Soldiers"), cell):
			return "soldier training or order"
	return ""


func train_soldier(soldiers: SoldierRequests, cell: Vector2i) -> bool:
	builder.global_position = interaction.cell_center(cell)
	if not soldiers.host_train(1, cell):
		return false
	soldiers.advance(60.0)
	return soldiers.soldiers().size() == 1 and soldiers.host_set_order(1, "hold")


func place(kind: StringName) -> Vector2i:
	var placer := ConstructionPlacer.new(world_map)
	var cell := find_cell(
		func(at: Vector2i) -> bool:
			return (
				WorldCellQueries.is_buildable(world_map, at + Vector2i(0, 4))
				and placer.can_place_geometry(kind, [at]).is_empty()
			)
	)
	if cell == Vector2i.MAX:
		printerr("late join no site for ", kind, " near ", world_map.resolve_player_spawn())
		return cell
	builder.global_position = interaction.cell_center(cell + Vector2i(0, 4))
	var applied := (
		interaction.host_place_planks([cell], 1)
		if kind == BuildCosts.PLANK
		else requests.host_place(kind, [cell], 1)
	)
	if not applied:
		printerr(
			"late join placement refused ",
			kind,
			" at ",
			cell,
			": ",
			placer.can_place_geometry(kind, [cell])
		)
	return cell if applied else Vector2i.MAX


func find_cell(predicate: Callable, origin := Vector2i.MAX) -> Vector2i:
	if origin == Vector2i.MAX:
		origin = world_map.resolve_player_spawn()
	for radius in range(1, 65):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := origin + Vector2i(x, y)
				if predicate.call(cell):
					return cell
	return Vector2i.MAX


func exercise_tower(main: Node, capture: TowerCapture, cell: Vector2i) -> bool:
	var id: int = world_map.structure_placement_at(cell)["id"]
	var peer: int = main.multiplayer.get_peers()[0]
	var health: BuildingHealth = main.get_node("World/BuildingHealth")
	if not health.host_damage(id, 3, peer):
		return false
	var visitor := main.get_node("World/" + str(peer)) as Node2D
	var old_position := visitor.global_position
	var flag: Vector2i = cell + Vector2i.UP
	visitor.global_position = interaction.cell_center(flag)
	var changed := capture.tick(1.0)
	visitor.global_position = old_position
	return changed


func clock() -> Node:
	return root.get_node("DayNight")


func publish_state(main: Node) -> void:
	write_result(
		{
			"state": Digest.capture(main, clock()),
			"clock": clock().elapsed,
		},
		true
	)
