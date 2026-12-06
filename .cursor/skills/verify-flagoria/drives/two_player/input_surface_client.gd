## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Launch both roles with FLAGORIA_INPUT_SYNC pointing to the same empty directory.

const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Fixture := preload("res://tests/helpers/construction_fixture.gd")
const BUILDINGS := "CanvasLayer1/BuildingsButton"
const WALL_ACTION := "CanvasLayer1/WallPrompt/Actions/WallAction"
const ORDERS := "CanvasLayer1/SoldierOrderButton"
const TRAIN := "CanvasLayer1/BarracksTrain/Rows/TrainButton"
const TRADER := "CanvasLayer1/TraderPanel"

var _sync: String
var _map: TileMap
var _inventory: Inventory
var _peer := 0
var _sequence := 0
var _interaction: Interaction
var _port := int(OS.get_environment("FLAGORIA_INPUT_PORT"))


func host_from_menu() -> void:
	current_scene.host_port = _port
	await super.host_from_menu()


func run() -> void:
	var role := OS.get_environment("FLAGORIA_INPUT_ROLE")
	_sync = OS.get_environment("FLAGORIA_INPUT_SYNC")
	if role not in ["host", "client"] or not DirAccess.dir_exists_absolute(_sync) or _port <= 0:
		_fail("set FLAGORIA_INPUT_ROLE, FLAGORIA_INPUT_SYNC and FLAGORIA_INPUT_PORT")
		return
	var hosting := role == "host"
	if not hosting and not await _await_file("ready"):
		_fail("host did not open the world")
		return
	var started := await start_game() if hosting else await _join_from_menu(_port)
	if not started:
		return
	_map = current_scene.get_node(WORLD_MAP)
	_inventory = current_scene.get_node(INVENTORY)
	_interaction = current_scene.get_node(INTERACTION)
	if hosting:
		done(await _observe())
	else:
		_peer = get_multiplayer().get_unique_id()
		var ok := await _exercise()
		_write("complete", str(ok))
		done(ok)


func _write(label: String, value := "ok") -> bool:
	var file := FileAccess.open(_file(label + "-pending"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(value)
	file.close()
	return DirAccess.rename_absolute(_file(label + "-pending"), _file(label)) == OK


func _file(label: String) -> String:
	return _sync.path_join("897-" + label)


func _await_file(label: String, seconds := 30.0) -> bool:
	return await wait_until(func() -> bool: return FileAccess.file_exists(_file(label)), seconds)


func _trade_target() -> Vector2i:
	var post: TraderPost = current_scene.get_node("World/Traders")
	if not await wait_until(func() -> bool: return post.trader() != null, 5.0):
		return Vector2i.MAX
	var target := _map.local_to_map(_map.to_local(post.trader().global_position))
	if not await _wheel(ToolWheel.Tool.CHOP) or not await _walk_near(target, 35.0):
		return Vector2i.MAX
	await tap_cell(target)
	return target


func _trade() -> bool:
	step("client approaches the trader and sees a disabled trade action")
	var target := await _trade_target()
	var panel: TraderPanel = current_scene.get_node(TRADER)
	if target == Vector2i.MAX or not panel.visible:
		return _check_failure("client could not open the trader from %s" % _feet())
	var initial := BuildCosts.balance(_inventory)
	var exchange: Button = panel.get_node("Body/Actions/Exchange")
	var shortage: RichTextLabel = panel.get_node("Body/Details/Shortage")
	if not exchange.disabled or not shortage.is_visible_in_tree():
		await snapshot("trade-refusal-missing")
		return _check_failure("expected a visible shortage and disabled trade action")
	await click(TRADER + "/Body/Actions/Exchange")
	if BuildCosts.balance(_inventory) != initial or not await _observe_both("debits", target, 0):
		return _check_failure("disabled trade changed inventory")
	await snapshot("trade-cost-refused")
	await click(TRADER + "/Body/Actions/Close")

	step("client exchanges wood for stone")
	await grant_resources("AddWood")
	await tap_cell(target)
	await click(TRADER + "/Body/Actions/Exchange")
	var feedback: RichTextLabel = panel.get_node("Body/Details/Feedback")
	if not await wait_until(
		func() -> bool:
			return (
				feedback.is_visible_in_tree()
				and feedback.get_parsed_text().strip_edges() == "+2 received"
			),
		3.0
	):
		return _check_failure("trade was not accepted: '%s'" % feedback.get_parsed_text())
	await snapshot("client-trade-complete")
	return (
		BuildCosts.balance(_inventory) == initial + Vector2i(95, 2)
		and await _observe_both("debits", target, 5)
	)


func _feet() -> Vector2i:
	var shape := hero().get_node("CollisionShape2D") as Node2D
	return _map.local_to_map(_map.to_local(shape.global_position))


func _walk_near(target: Vector2i, reach: float) -> bool:
	var center := _map.to_global(_map.map_to_local(target))
	var blocked: Array[Vector2i] = []
	var remote := current_scene.get_node_or_null("World/1") as Node2D
	if remote != null and remote != hero():
		blocked.append(_map.local_to_map(_map.to_local(remote.global_position)))
	for _attempt in 5:
		if hero().global_position.distance_to(center) <= reach:
			return true
		var here := _feet()
		var path := _approach_route(here, target, reach, blocked)
		if path.is_empty():
			break
		for waypoint in path.slice(1):
			if not await Walk.walk(self, _map, hero(), waypoint):
				blocked.append(waypoint)
				break
			if hero().global_position.distance_to(center) <= reach:
				return true
	return false


func _approach_route(
	here: Vector2i, target: Vector2i, reach: float, blocked: Array[Vector2i]
) -> Array[Vector2i]:
	var available := get_multiplayer().get_unique_id()
	var direct := Walk.route(_map, here, target, available, blocked)
	if not direct.is_empty():
		return direct
	var radius := int(reach / 16.0)
	var candidates: Array[Vector2i] = []
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var cell := target + Vector2i(x, y)
			if Vector2(x, y).length() * 16.0 < reach and _map.predicted_clear(cell):
				candidates.append(cell)
	candidates.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return a.distance_squared_to(here) < b.distance_squared_to(here)
	)
	for cell in candidates.slice(0, 12):
		var path := Walk.route(_map, here, cell, available, blocked)
		if not path.is_empty():
			return path
	return []


func _check_failure(message: String) -> bool:
	printerr("input surfaces: ", message)
	return false


func _observe() -> bool:
	if (
		not _write("ready")
		or not await wait_until(
			func() -> bool: return get_multiplayer().get_peers().size() == 1, 40.0
		)
	):
		return false
	_peer = get_multiplayer().get_peers()[0]
	var initial := BuildCosts.balance(_inventory)
	while not FileAccess.file_exists(_file("complete")):
		var request := "request-%d" % _sequence
		if not await wait_until(
			func() -> bool:
				return (
					FileAccess.file_exists(_file(request))
					or FileAccess.file_exists(_file("complete"))
				),
			100.0
		):
			return _check_failure("client did not send the next checkpoint")
		if not FileAccess.file_exists(_file(request)):
			break
		var data: Array = JSON.parse_string(FileAccess.get_file_as_string(_file(request)))
		if data[0] == "prepare-tower":
			var tower := await _host_tower()
			if (
				tower == Vector2i.MAX
				or not _write("reply-%d" % _sequence, JSON.stringify([tower.x, tower.y]))
			):
				return _check_failure("host could not prepare the ownership fixture")
			initial = BuildCosts.balance(_inventory)
			_sequence += 1
			continue
		var cell := Vector2i(int(data[1]), int(data[2]))
		step("host observes %s at %s" % [data[0], cell])
		var ok := await wait_until(func() -> bool: return _state(data[0], cell) == data[3], 5.0)
		if not ok:
			printerr("host expected ", data[3], " and saw ", _state(data[0], cell))
		if not _write("reply-%d" % _sequence, str(ok)):
			return false
		_sequence += 1
	return (
		FileAccess.get_file_as_string(_file("complete")) == "true"
		and BuildCosts.balance(_inventory) == initial
	)


func _observe_both(kind: String, cell: Vector2i, expected: Variant) -> bool:
	if not await wait_until(func() -> bool: return _state(kind, cell) == expected, 6.0):
		return _check_failure(
			"%s at %s expected %s, saw %s" % [kind, cell, expected, _state(kind, cell)]
		)
	var reply := "reply-%d" % _sequence
	if not _write("request-%d" % _sequence, JSON.stringify([kind, cell.x, cell.y, expected])):
		return false
	_sequence += 1
	return await _await_file(reply, 8.0) and FileAccess.get_file_as_string(_file(reply)) == "true"


func _state(kind: String, cell: Vector2i) -> Variant:
	var value: Variant
	match kind:
		"structure":
			var placement: Dictionary = _map.structure_placement_at(cell)
			value = str(placement.get("name", "")) if placement.get("owner") == _peer else ""
		"out-of-reach":
			var actor := current_scene.get_node_or_null("World/%d" % _peer) as Node2D
			value = (
				actor != null
				and (
					actor.global_position.distance_to(_interaction.cell_center(cell))
					> Interaction.REACH + Interaction.REACH_SLACK
				)
			)
		"owner":
			value = int(_map.structure_placement_at(cell).get("owner", 0))
		"wall":
			value = _map.wall_state(cell).get("owner", 0) == _peer
		"gate":
			value = _map.is_owned_gate(cell, _peer)
		"bridge":
			value = _map.has_bridge(cell)
		"cut":
			value = _map.has_cut(cell)
		"removed":
			value = _map.object_changes().get(WorldSave.chunk_key(cell), {}).has(
				WorldSave.cell_key(cell)
			)
		"order":
			var soldier := _soldier()
			value = soldier.order if soldier != null else ""
		"debits":
			value = (
				_inventory.issued_charges(_peer).x
				if get_multiplayer().is_server()
				else _inventory.processed_charges.x
			)
		"rotation":
			value = int(_map.structure_placement_at(cell).get("rotation", -1))
		"bomb":
			var bombs: BombThrows = current_scene.get_node("World/BombThrows")
			value = (
				not bombs.is_ready(_peer)
				if get_multiplayer().is_server()
				else bombs.has_phase(BombThrows.Phase.FUSE)
			)
		"host-health":
			var host := current_scene.get_node_or_null("World/1") as Node2D
			value = host.get_node("Health").health if host != null else 0
	return value


func _exercise() -> bool:
	var trade_ok := await _trade()
	var combat_ok := await _combat()
	var gathers_ok := await _gather()
	var refusals_ok := await _refusals()
	var build_ok := await _build()
	return trade_ok and gathers_ok and refusals_ok and build_ok and combat_ok


func _host_tower() -> Vector2i:
	step("host places a tower for client refusal checks")
	await grant_resources("AddWood")
	var cell := await _site(BuildCosts.TOWER, 0)
	if cell == Vector2i.MAX or not await _pick(BuildPlacement.Tool.TOWER):
		return Vector2i.MAX
	await _drag_site(cell)
	if _map.structure_placement_at(cell).get("owner") != 1:
		return Vector2i.MAX
	await snapshot("host-owned-tower")
	return cell


func _refusals() -> bool:
	var sequence := _sequence
	var response := "reply-%d" % sequence
	_sequence += 1
	if (
		not _write("request-%d" % sequence, JSON.stringify(["prepare-tower"]))
		or not await _await_file(response, 40.0)
	):
		return _check_failure("host tower fixture was unavailable")
	var coordinates: Array = JSON.parse_string(FileAccess.get_file_as_string(_file(response)))
	var target := Vector2i(int(coordinates[0]), int(coordinates[1]))
	if (
		not await _observe_both("owner", target, 1)
		or not await _pick(BuildPlacement.Tool.DEMOLISH, 1)
	):
		return false

	step("client taps the host tower beyond the host's range")
	if not await _walk_near(target, 132.0) or not await _observe_both("out-of-reach", target, true):
		return _check_failure("could not approach the tower while staying outside range")
	var range_ok := await _demolish_refused(target, "out of reach")

	step("client taps the host tower in reach")
	if not await _walk_near(target, 61.0):
		return _check_failure("could not approach the host tower")
	var ownership_ok := await _demolish_refused(target, "not yours")
	return range_ok and ownership_ok


func _demolish_refused(target: Vector2i, reason: String) -> bool:
	var balance := BuildCosts.balance(_inventory)
	await tap_cell(target)
	if not await wait_until(func() -> bool: return _interaction.build.reasons == [reason], 4.0):
		return _check_failure("expected %s, saw %s" % [reason, _interaction.build.reasons])
	await snapshot("client-refused-" + reason.replace(" ", "-"))
	return await _observe_both("owner", target, 1) and BuildCosts.balance(_inventory) == balance


func _wheel(tool: ToolWheel.Tool) -> bool:
	var wheel: ToolWheel = current_scene.get_node("CanvasLayer1/ToolWheel")
	var button: Control = current_scene.get_node(TOOL_BUTTON)
	var at := to_window(button, button.size * 0.5)
	var direction: Vector2 = {
		ToolWheel.Tool.SWORD: Vector2.UP,
		ToolWheel.Tool.BOMB: Vector2.DOWN,
		ToolWheel.Tool.CHOP: Vector2.RIGHT,
		ToolWheel.Tool.COMMAND: Vector2.LEFT,
	}[tool]
	var offset := root.get_final_transform().basis_xform(direction.normalized() * 24.0)
	await BuildDrag.drag_touch(self, at, at + offset)
	return wheel.tool == tool


func _window_cell(cell: Vector2i) -> Vector2:
	return to_window(_map, _map.map_to_local(cell))


func _attack(offset := Vector2.ZERO) -> void:
	var attack: Node = current_scene.get_node("CanvasLayer1/TouchScreenButton")
	var press := root.get_final_transform() * Vector2(attack.aim_center())
	await BuildDrag.drag_touch(self, press, press + offset)


func _aim_at(cell: Vector2i) -> Vector2:
	return _window_cell(cell) - to_window(hero(), Vector2.ZERO)


func _gather() -> bool:
	if not await _wheel(ToolWheel.Tool.CHOP):
		return _check_failure("wheel did not select Chop")
	var found := {}
	var origin := _feet()
	var nearest := {}
	for y in range(-12, 13):
		for x in range(-12, 13):
			var cell := origin + Vector2i(x, y)
			if not _interaction.chop_in_reach(cell):
				continue
			var kind := ""
			if _map.choppable(cell) != null:
				kind = "cut"
			elif _map.mineable_rock(cell):
				kind = "rock"
			var distance := Vector2(x, y).length_squared()
			if not kind.is_empty() and distance < nearest.get(kind, INF):
				nearest[kind] = distance
				found[kind] = cell
	var flower := _flower(origin)
	if flower != Vector2i.MAX:
		found["flower"] = flower
	var success := true
	for target: String in ["cut", "rock", "flower"]:
		if not found.has(target):
			success = _check_failure("no nearby " + target)
			continue
		step("client aims Chop at " + target)
		var cell: Vector2i = found[target]
		if target == "flower" and not _interaction.chop_in_reach(cell):
			if not await _walk_near(cell, 140.0):
				success = _check_failure("could not approach flower")
				continue
		var kind := "cut" if target == "cut" else "removed"
		for _swing in 5 if target == "rock" else 1:
			await _attack(_aim_at(cell) * 1.15)
			await wait_until(
				func() -> bool: return _state(kind, cell) or not _interaction.chopping(), 4.0
			)
			if _state(kind, cell):
				break
		if not await _observe_both(kind, cell, true):
			success = false
		else:
			await snapshot("client-" + target)
	return success


func _flower(origin: Vector2i) -> Vector2i:
	for radius in range(1, 41):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := origin + Vector2i(x, y)
				if _map.predict_cell(cell)[1] == TileCatalog.FLOWER:
					return cell
	return Vector2i.MAX


func _pick(tool: BuildPlacement.Tool, taps := 2) -> bool:
	await click(BUILDINGS)
	await _choose_building(tool, taps)
	return _interaction.build.tool == tool


func _drag_site(cell: Vector2i) -> void:
	var center := root.get_visible_rect().get_center()
	var origin := _interaction.build.cell_at(center)
	var finger := root.get_final_transform() * (center + Vector2(0, -48))
	await BuildDrag.drag_touch(self, finger, finger + _window_cell(cell) - _window_cell(origin))


func _build() -> bool:
	await grant_resources()
	if not await wait_until(
		func() -> bool:
			return BuildCosts.balance(_inventory).min(Vector2i(999, 999)) == Vector2i(999, 999),
		5.0
	):
		return _check_failure("resource grant left balance at %s" % BuildCosts.balance(_inventory))
	var success := await _bridge_and_wall()
	var footprints := [
		BuildPlacement.Tool.BARRACKS,
		BuildPlacement.Tool.MINE,
		BuildPlacement.Tool.SAWMILL,
		BuildPlacement.Tool.CASTLE,
		BuildPlacement.Tool.GUARD,
		BuildPlacement.Tool.BALLISTA,
	]
	for tool in footprints:
		var kind := BuildToolRow.footprint_kind(tool)
		step("client chooses and places " + str(kind))
		var turns := 1 if tool == BuildPlacement.Tool.BALLISTA else 0
		var target := await _site(kind, turns)
		if target == Vector2i.MAX:
			success = _check_failure("no reachable site for " + str(kind))
			continue
		if not await _pick(tool):
			return _check_failure("Buildings did not select " + str(kind))
		if turns > 0:
			await click("CanvasLayer1/BuildPlacementPrompt/Actions/FootprintRotateButton")
		await _drag_site(target)
		if not await _observe_both("structure", target, BuildCosts.NAMED_STRUCTURES[kind]):
			success = false
			continue
		if turns > 0 and not await _observe_both("rotation", target, turns):
			success = false
		await snapshot("client-placed-" + str(kind))
		if tool == BuildPlacement.Tool.BARRACKS:
			success = await _soldier_orders(target) and success
	return success


func _bridge_and_wall() -> bool:
	step("client places planks at the channel")
	if (
		not await _walk_near(Fixture.SHORE, 20.0)
		or not await Walk.walk(self, _map, hero(), Fixture.SHORE)
		or not await _pick(BuildPlacement.Tool.PLANK)
	):
		return _check_failure("could not reach the channel or select Plank")
	await _drag_site(Fixture.WEST_RUN.back())
	if not await _observe_both("bridge", Fixture.WEST_RUN.back(), true):
		return _check_failure(
			"first plank refusal: %s, shore: %s" % [_interaction.build.reasons, _feet()]
		)
	await _drag_site(Fixture.EAST_RUN.back())
	if not await _observe_both("bridge", Fixture.EAST_RUN.back(), true):
		return false
	await snapshot("client-bridge")
	return await _build_wall()


func _build_wall() -> bool:
	for cell in Fixture.WEST_RUN + Fixture.EAST_RUN + [Fixture.FAR_SHORE]:
		if not await Walk.walk(self, _map, hero(), cell):
			return _check_failure("could not cross bridge")
	step("client places a supporting tower")
	if (
		not await Walk.walk(self, _map, hero(), Fixture.SOUTH)
		or not await _pick(BuildPlacement.Tool.TOWER)
	):
		return false
	await _drag_site(Fixture.TOWER)
	if not await _observe_both("structure", Fixture.TOWER, "tower_wood"):
		return false
	return await _wall_gate()


func _wall_gate() -> bool:
	step("client places a wall starter, extends it, and toggles a gate")
	if not await _pick(BuildPlacement.Tool.WALL):
		return false
	await tap_cell(Fixture.WALLS.front())
	await click(WALL_ACTION)
	if not await _observe_both("wall", Fixture.WALLS.front(), true):
		return false
	await click(WALL_ACTION)
	await BuildDrag.drag_touch(
		self, _window_cell(Fixture.WALLS.front()), _window_cell(Fixture.WALLS.back())
	)
	if not await _observe_both("wall", Fixture.WALLS.back(), true):
		return false
	await tap_cell(Fixture.GATE)
	if not await _observe_both("gate", Fixture.GATE, true):
		return false
	await snapshot("client-gate")
	return await _demolish(Fixture.TOWER)


func _site(kind: StringName, turns: int) -> Vector2i:
	var placer := ConstructionPlacer.new(_map)
	var origin := _feet()
	for radius in range(2, 28):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := origin + Vector2i(x, y)
				if not placer.can_place_geometry(kind, [cell], turns).is_empty():
					continue
				if (
					kind == BuildCosts.BARRACKS
					and SoldierRequests.spawn_cell(_map, cell, turns) == Vector2.INF
				):
					continue
				if not _interaction.in_reach(cell) and not await _walk_near(cell, 65.0):
					continue
				if placer.can_place_geometry(kind, [cell], turns).is_empty():
					return cell
	return Vector2i.MAX


func _demolish(target: Vector2i) -> bool:
	step("client demolishes the tower through the radial")
	if not await _pick(BuildPlacement.Tool.DEMOLISH, 1):
		return false
	var before := _inventory.count_of(Inventory.WOOD)
	await tap_cell(target)
	return (
		await _observe_both("owner", target, 0)
		and _inventory.count_of(Inventory.WOOD) == before + 5
	)


func _soldier() -> Soldier:
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	for unit: Soldier in requests.soldiers():
		if unit.is_owned_alive(_peer):
			return unit
	return null


func _soldier_orders(barracks: Vector2i) -> bool:
	step("client trains a soldier, then confirms each order from the live ring")
	var train := current_scene.get_node(TRAIN) as Button
	for offset in [Vector2i.ONE, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i(-1, 1)]:
		if train.visible:
			break
		if _map.predicted_clear(barracks + offset):
			await _walk_near(barracks + offset, 9.0)
	if not await wait_until(func() -> bool: return train.visible and not train.disabled, 4.0):
		return _check_failure("train button unavailable")
	await click(TRAIN)
	if not await _observe_both("order", Vector2i.ZERO, "follow"):
		return false
	await snapshot("client-soldier-trained")
	return await _issue_orders()


func _issue_orders() -> bool:
	var radial: RadialMenu = current_scene.get_node(SoldierOrderRadial.RADIAL_PATH)
	for order in ["hold", "move", "guard", "attack", "regroup", "follow"]:
		step("client orders " + order)
		await click(ORDERS)
		await _tap_radial(radial, SoldierOrderRadial.ORDERS.find(order))
		if order in ["move", "guard"]:
			await tap_cell(_feet() + Vector2i.DOWN * 2, _hold_destination)
		elif order == "attack":
			var bombs: BombThrows = current_scene.get_node("World/BombThrows")
			var target := bombs.nearest_enemy(hero(), hero().global_position)
			if target == null:
				return _check_failure("no enemy in range of the order gesture")
			var cell := _map.local_to_map(_map.to_local(target.global_position))
			await tap_cell(cell, _hold_destination)
		if not await _observe_both("order", Vector2i.ZERO, order):
			return false
	await snapshot("client-soldier-orders")
	if not await _wheel(ToolWheel.Tool.COMMAND):
		return _check_failure("wheel did not select Command")
	await _attack()
	await tap_cell(_feet() + Vector2i.DOWN * 2)
	return await _observe_both("order", Vector2i.ZERO, "move")


func _hold_destination() -> void:
	var mode := current_scene.find_child("SoldierMoveMode", true, false)
	await wait_until(func() -> bool: return mode == null or not mode.active, 3.0)


func _combat() -> bool:
	step("client equips Sword through the wheel and hits the host")
	var host := current_scene.get_node_or_null("World/1") as Node2D
	if host == null or not await _wheel(ToolWheel.Tool.SWORD):
		return _check_failure("wheel did not select Sword, or host missing")
	var cell := _map.local_to_map(_map.to_local(host.global_position))
	if not await _walk_near(cell, 27.0):
		return _check_failure("client could not approach host with the sword")
	var health: PlayerHealth = host.get_node("Health")
	var before := health.health
	var aim := to_window(host, Vector2.ZERO) - to_window(hero(), AttackAim.ORIGIN)
	await _attack(aim.normalized() * 55.0)
	var sword_ok := await _observe_both("host-health", cell, before - 1)
	if sword_ok:
		await snapshot("client-sword-hit")

	step("client equips Bomb through the wheel and throws")
	if not await _wheel(ToolWheel.Tool.BOMB):
		return _check_failure("wheel did not select Bomb")
	await _attack()
	if not await _observe_both("bomb", cell, true):
		return _check_failure("host bomb never replicated")
	await snapshot("client-bomb-fuse")
	return sword_ok
