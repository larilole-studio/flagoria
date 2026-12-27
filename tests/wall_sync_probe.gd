extends "res://tests/helpers/probe_base.gd"
## One peer of a wall and city sync session (#498).
## Host: --host --save --port --out --mode. Client: --port --out --mode [--shot].

const PLACE_FRAMES := 480
const PLACE_RESEND_EVERY := 15

var _refused_wood := -1
var _saved_upgrade := false
var _place_error := ""
var _shot := false
var _placed_tower_id := -1
var _gap := Vector2i(1 << 20, 0)
## Cell the host erased after the open request. The sentinel means it has not.
var _erased := Vector2i(1 << 20, 0)


func _run() -> void:
	var mode := option("--mode", "watch")
	var shot := option("--shot")
	var host := has_option("--host")
	var save := option("--save")
	var main = await open_game(host)
	if main == null:
		printerr("wall_sync_probe: needs --port, --out, and the main scene")
		quit(1)
		return
	main.get_node("CanvasLayer2/MainMenu").hide()
	if mode in ["wall", "upgrade"]:
		install_round_trip(main)
	if host:
		var error := host_saved_game(main, save)
		if error != "":
			printerr("wall_sync_probe: could not host %s: %s" % [save, error])
			quit(1)
			return
		park_mobs(main)
		host_listening()
	else:
		await join_game(main)
	var world = main.get_node("World/worldMap")
	var phase := "idle"
	var opened := false
	var budget := WaitBudget.new(90000)
	while game_active(main, budget):
		if main.multiplayer == null:
			break
		var me: Node2D = local_player(main)
		var ready := main.world_params != null and me != null
		if not host and mode in ["wall", "upgrade", "city", "drive"] and phase == "idle" and ready:
			phase = "working"
			_place_error = await _do_place(main, world, me, mode)
			phase = "done"
		# The open file appears only once it has both coordinates (atomic rename).
		# An empty file is ignored: latching on create-before-write missed the
		# erase and the test then sat on its 15 s bound (one run, 22.9 s).
		if host and mode == "city" and not opened and FileAccess.file_exists(probe_out + ".open"):
			var text := FileAccess.get_file_as_string(probe_out + ".open").strip_edges()
			var bits := text.replace(",", " ").split(" ", false)
			if bits.size() >= 2 and bits[0].is_valid_int() and bits[1].is_valid_int():
				opened = true
				var cell := Vector2i(int(bits[0]), int(bits[1]))
				if not main.get_node("World/StructureRequests").host_erase_wall(cell):
					_place_error = "could not erase %s" % cell
				else:
					_erased = cell
		if (
			not host
			and mode == "drive"
			and phase == "done"
			and not _shot
			and _tower_in_cities(main)
		):
			if shot != "" and DisplayServer.get_name() != "headless":
				await _frames(20)
				await RenderingServer.frame_post_draw
				_shot = root.get_texture().get_image().save_png(shot) == OK
			else:
				_shot = true
		if host and mode == "upgrade" and not _saved_upgrade and not has_option("--reload"):
			_place_error = _stage_wall_upgrade_save(main, world, save)
			if not _place_error.is_empty():
				break
		if snapshot_due(main):
			_write(main, world, me)
		await process_frame
	finish(main, func() -> void: _write(main, world, local_player(main)))


func _peer_id(main) -> String:
	if main == null or main.multiplayer == null:
		return ""
	return str(main.multiplayer.get_unique_id())


func _do_place(main, world, me: Node2D, mode: String) -> String:
	var inventory: Inventory = main.get_node("Inventory")
	var requests = main.get_node("World/StructureRequests")
	var interaction: Interaction = main.get_node("World/Interaction")
	if mode in ["wall", "upgrade"]:
		var error := await _place_one_wall(main, world, me, inventory, requests, interaction)
		if error.is_empty() and mode == "upgrade":
			return await _upgrade_wall(main, world, inventory, requests)
		return error
	return await _place_city(main, world, me, requests, interaction, mode)


func _place_one_wall(
	main, world, me: Node2D, inventory: Inventory, requests, interaction: Interaction
) -> String:
	await fund_fixture(main, Vector2i(4, 0))
	var shore := _find_shore(world)
	if shore.is_empty():
		return "no reachable water cell"
	var water: Vector2i = shore[0]
	var error := await _wait_host_position(main, me, interaction.cell_center(shore[1]), 5000)
	if error != "":
		return error
	var before := inventory.count_of(Inventory.WOOD)
	var bad: Array[Vector2i] = [water]
	if not requests.place(BuildCosts.WALL_BLOCK, bad):
		return "water request was not sent"
	if not await wait_for_round_trip(main):
		return "host did not acknowledge the water request"
	_refused_wood = inventory.count_of(Inventory.WOOD)
	if _refused_wood != before:
		return "refused request spent wood (%d -> %d)" % [before, _refused_wood]
	var spot: Vector2i = castle_touch(world, true)
	if spot.x == 1 << 20:
		return "no clear cell touching the castle"
	var stand := _stand_near(world, spot)
	if stand == Vector2i.MAX:
		return "no clear land near the wall"
	error = await _wait_host_position(main, me, interaction.cell_center(stand), 5000)
	if error != "":
		return error
	interaction.set_mode(Interaction.Mode.INTERACT)
	interaction.build.set_tool(BuildPlacement.Tool.WALL)
	var point := interaction.get_canvas_transform() * interaction.cell_center(spot)
	interaction.build.update_preview(point, point)
	var wall := interaction.build.wall
	if not wall.place_starter():
		return "wall starter request was not sent"
	wall.start_extension()
	if wall.extending() or wall.can_extend():
		return "Extend unlocked before the host reply"
	var budget := WaitBudget.new(5000)
	while budget.has_time() and not wall.can_extend():
		await process_frame
	if not wall.can_extend() or not world.has_wall(spot):
		return "wall starter was not confirmed: %s" % wall.refusal
	wall.start_extension()
	if not wall.extending():
		return "confirmed starter did not enable Extend"
	return ""


func _stage_wall_upgrade_save(main: Node, world: TileMap, save: String) -> String:
	var walls: Array = world.free_wall_cells()
	if walls.is_empty():
		return ""
	var target: Vector2i = walls[0]
	var level: int = world.wall_state(target)["level"]
	if level == 1 and world.wall_hp(target) == 14:
		var requests: StructureRequests = main.get_node("World/StructureRequests")
		if not requests.host_damage_wall(target):
			return "could not damage the wooden wall"
	elif level == 15:
		main.save_name = save.get_file().get_basename()
		var menu: Node = main.get_node("CanvasLayer1/InGameMenu")
		var result: Dictionary = menu.save_world()
		_saved_upgrade = result["error"] == ""
		return result["error"]
	return ""


func _upgrade_wall(main, world, inventory: Inventory, requests: StructureRequests) -> String:
	var target: Vector2i = world.free_wall_cells()[0]
	if (
		not requests.toggle_wall_gate(target)
		or not await wait_for_state(
			func() -> bool:
				return world.wall_hp(target) == 13 and world.wall_state(target).get("gate", false),
			5000
		)
	):
		return "the host did not send the damaged wooden gate"
	if (
		not requests.place(BuildCosts.WALL_UPGRADE, [target])
		or not await wait_for_round_trip(main)
		or world.wall_hp(target) != 13
		or inventory.count_of(Inventory.STONE) != 0
	):
		return "unaffordable upgrade did not preserve the damaged wall and stone"
	var previous_balance := BuildCosts.balance(inventory)
	if not await fund_fixture(main, Vector2i(119, 133)):
		return "could not fund wall progression"
	var expected_hp := {5: 24, 6: 27, 10: 38, 11: 41, 15: 52}
	for level in range(2, 16):
		if (
			not requests.place(BuildCosts.WALL_UPGRADE, [target])
			or not await wait_for_state(
				func() -> bool: return world.wall_state(target).get("level") == level, 5000
			)
		):
			return "host did not send wall level %d" % level
		if expected_hp.has(level) and world.wall_hp(target) != expected_hp[level]:
			return "wrong damaged gate HP at level %d" % level
	if not await wait_for_round_trip(main) or BuildCosts.balance(inventory) != previous_balance:
		return "progression did not charge the expected 119 wood and 133 stone"
	var cap_test_balance := Vector2i(20, 20)
	if not await fund_fixture(main, cap_test_balance):
		return "could not fund max level refusal"
	if not requests.place(BuildCosts.WALL_UPGRADE, [target]) or not await wait_for_round_trip(main):
		return "could not send a max level upgrade request"
	if (
		world.wall_hp(target) != 52
		or BuildCosts.balance(inventory) != previous_balance + cap_test_balance
	):
		return "max level upgrade altered the gate or charged resources"
	return ""


func _place_city(
	main, world, me: Node2D, requests, interaction: Interaction, mode: String
) -> String:
	## Map seed is fixed by the test (seed 11). Each place waits until the host
	## has this body, then until that place is on the map. No wall-clock sleep:
	## a short sleep raced the position sync and a rejected place then burned
	## the 8 s apply bound.
	await fund_fixture(main, Vector2i(80, 0))
	var spot: Dictionary = _ring_spot(world)
	if spot.is_empty():
		return "no 5x5 clear ring"
	var anchor: Vector2i = spot["anchor"]
	_gap = spot["gap"]
	var err := await _wait_host_position(main, me, interaction.cell_center(spot["stand"]), 5000)
	if err != "":
		return err
	var sides: Array = spot["sides"]
	if mode == "city":
		# Submit the first side before the tower exists to exercise host-side
		# acceptance of a freestanding run in the existing sync scenario.
		var first: Array[Vector2i] = sides.pop_front()
		var starter_err := await _place_wall_side_until_applied(me, requests, world, first)
		if starter_err != "":
			return starter_err
	var tower_cell: Array[Vector2i] = [anchor]
	if not requests.place(BuildCosts.TOWER, tower_cell):
		return "tower place was not sent"
	var owner: int = main.multiplayer.get_unique_id()
	if not await wait_for_state(
		func() -> bool:
			_placed_tower_id = _tower_at(world, anchor, owner)
			return _placed_tower_id > 0,
		8000
	):
		return "wooden tower at %s was not applied for peer %d" % [anchor, owner]
	var flag: Vector2i = ConstructionPlacer.new(world).flag_for(BuildCosts.TOWER, anchor, 0)
	err = await _wait_host_position(main, me, interaction.cell_center(flag), 5000)
	if err != "":
		return err
	for side in sides:
		var run: Array[Vector2i] = side
		var side_err := await _place_wall_side_until_applied(me, requests, world, run)
		if side_err != "":
			return side_err
	if not _ring_applied(world, spot["ring"]):
		return "ring was not applied"
	if mode == "city":
		if not requests.toggle_wall_gate(_gap):
			return "gate toggle was not sent"
		if not await wait_for_state(
			func() -> bool: return world.wall_state(_gap).get("gate", false), 5000
		):
			return "gate toggle was not applied"
	return ""


func _place_wall_side_until_applied(me: Node2D, requests, world, run: Array[Vector2i]) -> String:
	## The host reach-rejects a request that arrives before this teleport
	## replicates, and a sent RPC is not retried. Resend on a physics-frame
	## cadence until the run is on the map or a frame deadline passes.
	var tree := me.get_tree()
	var sent := false
	var frames := 0
	while frames < PLACE_FRAMES and not _cells_walled(world, run):
		if frames % PLACE_RESEND_EVERY == 0:
			if requests.place(BuildCosts.WALL_BLOCK, run):
				sent = true
		await tree.physics_frame
		frames += 1
	if _cells_walled(world, run):
		return ""
	if not sent:
		return "wall side was not sent"
	return "wall side was not applied after %d physics frames" % frames


func _wait_host_position(main, me: Node2D, where: Vector2, ms: int) -> String:
	var sync := me.get_node_or_null("MultiplayerSynchronizer")
	if sync is MultiplayerSynchronizer:
		(sync as MultiplayerSynchronizer).replication_interval = 0.0
	var peer_id := str(main.multiplayer.get_unique_id())
	var budget := WaitBudget.new(ms)
	while budget.has_time():
		_pin(me, where)
		if host_sees_position(peer_id, where):
			return ""
		await process_frame
	return "host did not ack the player at %s" % where


func _pin(me: Node2D, where: Vector2) -> void:
	me.global_position = where
	if me is CharacterBody2D:
		(me as CharacterBody2D).velocity = Vector2.ZERO


func _cells_walled(world, cells: Array) -> bool:
	for cell in cells:
		if not world.has_wall(cell):
			return false
	return true


func _find_shore(world) -> Array[Vector2i]:
	var spawn: Vector2i = world.resolve_player_spawn()
	for r in range(0, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var cell := spawn + Vector2i(dx, dy)
				if not world.is_open_sea(cell):
					continue
				var stand := _stand_near(world, cell)
				if stand != Vector2i.MAX:
					return [cell, stand]
	return []


func _stand_near(world, target: Vector2i) -> Vector2i:
	for distance: int in [3, 2, 1]:
		for direction: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			var cell := target + direction * distance
			if world.predicted_clear(cell):
				return cell
	return Vector2i.MAX


func _ring_spot(world) -> Dictionary:
	var structure := StructurePlacer.load_named("tower_wood")
	if structure == null:
		return {}
	var spawn: Vector2i = world.resolve_player_spawn()
	for radius in range(3, 48):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell := spawn + Vector2i(dx, dy)
				var found := _ring_at(world, structure, cell)
				if not found.is_empty():
					return found
	return {}


func _ring_at(world, structure: Structure, cell: Vector2i) -> Dictionary:
	if not _rect_clear(world, cell, 5):
		return {}
	var anchor: Vector2i = cell + Vector2i(2, 3)
	var one: Array[Vector2i] = [anchor]
	if not ConstructionPlacer.new(world).can_place_geometry(BuildCosts.TOWER, one).is_empty():
		return {}
	var ring := _perimeter(cell, cell + Vector2i(4, 4))
	var foot: Dictionary = StructurePlacer.footprint(structure, anchor)
	for r in ring:
		if foot.has(r) or not world.predicted_clear(r):
			return {}
	return {
		"anchor": anchor,
		# The west side has clear ground for the builder's feet and body
		# and stays outside the tower footprint while the host places it.
		"stand": cell + Vector2i(0, 3),
		"gap": cell + Vector2i(2, 0),
		"ring": ring,
		"sides":
		[
			_span(cell, true, 0, 0, 4),
			_span(cell, false, 4, 1, 3),
			_span(cell, true, 4, 0, 4),
			_span(cell, false, 0, 1, 3),
		],
	}


func _rect_clear(world, origin: Vector2i, size: int) -> bool:
	if not WorldCellQueries.area_on_land(world, origin, Vector2i(size, size)):
		return false
	for y in size:
		for x in size:
			var c := origin + Vector2i(x, y)
			if not world.predicted_clear(c) or world.has_wall(c) or world._structures.has_cell(c):
				return false
	return true


func _perimeter(lo: Vector2i, hi: Vector2i) -> Array:
	var out: Array = []
	for x in range(lo.x, hi.x + 1):
		out.append(Vector2i(x, lo.y))
		out.append(Vector2i(x, hi.y))
	for y in range(lo.y + 1, hi.y):
		out.append(Vector2i(lo.x, y))
		out.append(Vector2i(hi.x, y))
	return out


func _span(origin: Vector2i, horizontal: bool, fixed: int, a: int, b: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in range(a, b + 1):
		out.append(origin + (Vector2i(i, fixed) if horizontal else Vector2i(fixed, i)))
	return out


func _ring_applied(world, ring: Array) -> bool:
	for cell in ring:
		if not world.has_wall(cell):
			return false
	return true


func _tower_id(world) -> int:
	var placed: Dictionary = world.placed_structures()
	for id in placed:
		if str(placed[id]["name"]) == "tower_wood":
			return int(id)
	return -1


func _tower_at(world, anchor: Vector2i, owner: int) -> int:
	var entry: Dictionary = world.structure_placement_at(anchor)
	if (
		entry.get("name") == DefenseStats.WOOD
		and entry.get("owner") == owner
		and entry.get("anchor") == anchor
	):
		return int(entry["id"])
	return -1


func _tower_in_cities(main) -> bool:
	var cities = main.get_node("World/Cities")
	return cities.cities.has(_placed_tower_id)


func _wait(ms: int) -> void:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		await process_frame


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _write(main, world, me: Node2D) -> void:
	var walls: Array = []
	var autos: Array = []
	var cities: Array = []
	var tower := -1
	if main != null and main.world_params != null:
		tower = _tower_id(world) if main.multiplayer.is_server() else _placed_tower_id
		var cells: Array = world.free_wall_cells()
		cells.sort_custom(
			func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y)
		)
		for cell: Vector2i in cells:
			var caps: PackedStringArray = PackedStringArray(world._walls.cap_names(cell))
			walls.append(
				[
					cell.x,
					cell.y,
					WallBuilder._atlas_wall_name(world._walls.piece(cell)),
					",".join(caps),
					world.wall_state(cell).get("owner", 0),
					world.wall_hp(cell),
					world.wall_state(cell).get("level", 0)
				]
			)
		var auto_cells: Array = world._structures.auto_cells().keys()
		auto_cells.sort_custom(
			func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y)
		)
		for cell: Vector2i in auto_cells:
			autos.append(
				[cell.x, cell.y, WallBuilder._atlas_wall_name(world._structures.object_at(cell))]
			)
		var node = main.get_node("World/Cities")
		var ids: Array = node.cities.keys()
		ids.sort()
		for id in ids:
			var city: Dictionary = node.cities[id]
			var ring: Array = city["walls"].keys()
			var interior: Array = city["interior"].keys()
			ring.sort()
			interior.sort()
			cities.append([int(id), world.placed_structures()[id]["owner"], ring, interior])
	var inventory: Inventory = main.get_node("Inventory") if main != null else null
	write_result(
		{
			"id": _peer_id(main),
			"ready": main != null and main.world_params != null and me != null,
			"wood": inventory.count_of(Inventory.WOOD) if inventory != null else -1,
			"refused_wood": _refused_wood,
			"saved_upgrade": _saved_upgrade,
			"place_error": _place_error,
			"shot": _shot,
			"tower_id": tower,
			"gap": [_gap.x, _gap.y],
			"erased": [_erased.x, _erased.y],
			"peers": peer_positions(main),
			"walls": walls,
			"autos": autos,
			"cities": cities,
			"errors": _errors.snapshot(),
		}
	)
