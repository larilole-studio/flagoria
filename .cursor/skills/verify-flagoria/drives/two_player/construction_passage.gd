## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Launch the host first, then the client on the same port.

const Fixture := preload("res://tests/helpers/construction_fixture.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const BUILDINGS := "CanvasLayer1/BuildingsButton"
const WALL_ACTION := "CanvasLayer1/WallPrompt/Actions/WallAction"

var _map: TileMap
var _port := int(OS.get_environment("FLAGORIA_CONSTRUCTION_PORT"))


func host_from_menu() -> void:
	current_scene.host_port = _port
	await super.host_from_menu()


func run() -> void:
	if _port <= 0:
		_fail("set FLAGORIA_CONSTRUCTION_PORT to an unused UDP port")
		return
	var client := OS.get_environment("FLAGORIA_CONSTRUCTION_ROLE") == "client"
	var ready := await _join_from_menu(_port) if client else await start_game()
	if not ready:
		return
	_map = current_scene.get_node(WORLD_MAP)
	done(await _build_and_cross() if client else await _observe())


func _build_and_cross() -> bool:
	step("walk to the channel with wood")
	await grant_resources("AddWood")
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	if not await wait_until(func() -> bool: return inventory.count_of(Inventory.WOOD) >= 100, 5.0):
		return false
	if not await _walk_to(Fixture.SHORE):
		return false
	await toggle_mode()
	if not await _build_bridge() or not await _build_gate():
		return false
	step("walk through the gate")
	if not await Walk.walk(self, _map, hero(), Fixture.NORTH):
		return false
	await snapshot("client-through-gate")
	return await wait_until(func() -> bool: return get_multiplayer().get_peers().is_empty(), 60.0)


func _build_bridge() -> bool:
	await _pick(BuildPlacement.Tool.PLANK)
	step("place two plank runs and check the join")
	await _drag_to(Fixture.WEST_RUN.back())
	if not await _bridge_is(Fixture.JOIN_PENDING):
		return false
	await snapshot("client-bridge-tip")
	await _drag_to(Fixture.EAST_RUN.back())
	if not await _bridge_is(Fixture.STRAIGHT):
		return false
	await snapshot("client-bridge-joined")
	step("add and remove the side plank")
	if not await _walk_cells(Fixture.WEST_RUN):
		return false
	await _drag_to(Fixture.BRANCH)
	if not await _bridge_is(Fixture.JUNCTION):
		return false
	await snapshot("client-bridge-junction")
	await _pick(BuildPlacement.Tool.DEMOLISH, 1)
	await tap_cell(Fixture.BRANCH)
	if not await _bridge_is(Fixture.STRAIGHT):
		return false
	await snapshot("client-bridge-branch-removed")
	return true


func _build_gate() -> bool:
	step("cross the bridge and place the supporting tower")
	if (
		not await _walk_cells(Fixture.EAST_RUN + [Fixture.FAR_SHORE])
		or not await _walk_to(Fixture.SOUTH)
	):
		return false
	await _pick(BuildPlacement.Tool.TOWER)
	await _drag_to(Fixture.TOWER)
	if not await wait_until(
		func() -> bool: return not _map.structure_placement_at(Fixture.TOWER).is_empty(), 5.0
	):
		return false

	step("place a wall run, then convert its center to an owned gate")
	await _pick(BuildPlacement.Tool.WALL)
	await tap_cell(Fixture.WALLS.front())
	await click(WALL_ACTION)
	if not await wait_until(func() -> bool: return _map.has_wall(Fixture.WALLS.front()), 5.0):
		return false
	await click(WALL_ACTION)
	await BuildDrag.drag_touch(
		self, _window_cell(Fixture.WALLS.front()), _window_cell(Fixture.WALLS.back())
	)
	if not await wait_until(func() -> bool: return Fixture.WALLS.all(_map.has_wall), 5.0):
		return false
	await snapshot("client-wall")
	await tap_cell(Fixture.GATE)
	if not await wait_until(
		func() -> bool: return _map.is_owned_gate(Fixture.GATE, get_multiplayer().get_unique_id()),
		5.0
	):
		return false
	await snapshot("client-gate")
	return true


func _observe() -> bool:
	step("wait for the client to join and build across the channel")
	if not await wait_until(func() -> bool: return get_multiplayer().get_peers().size() == 1, 35.0):
		return false
	var builder: int = get_multiplayer().get_peers()[0]
	if not await wait_until(
		func() -> bool:
			return (
				_map.is_owned_gate(Fixture.GATE, builder)
				or get_multiplayer().get_peers().is_empty()
			),
		90.0
	):
		return false
	if (
		get_multiplayer().get_peers().is_empty()
		or not await _walk_to(Fixture.SHORE)
		or not await _bridge_is(Fixture.STRAIGHT)
	):
		return false
	await snapshot("host-bridge-joined")
	step("cross the client's bridge and observe the client's gate")
	if (
		not await _walk_cells(Fixture.WEST_RUN + Fixture.EAST_RUN + [Fixture.FAR_SHORE])
		or not await _walk_to(Fixture.SOUTH)
	):
		return false
	await snapshot("host-client-gate")
	return Fixture.WALLS.all(_map.has_wall) and _map.is_owned_gate(Fixture.GATE, builder)


func _bridge_is(expected: Array) -> bool:
	if await wait_until(func() -> bool: return Fixture.bridge_tiles(_map) == expected, 5.0):
		return true
	printerr(
		"construction drive: bridge expected ", expected, ", observed ", Fixture.bridge_tiles(_map)
	)
	return false


func _walk_to(cell: Vector2i) -> bool:
	var occupied: Array[Vector2i] = []
	for peer in get_multiplayer().get_peers():
		var remote := current_scene.get_node_or_null("World/%d" % peer) as CharacterBody2D
		if remote != null:
			occupied.append(_feet_cell(remote))
	var start := _feet_cell(hero())
	var path := Walk.route(_map, start, cell, get_multiplayer().get_unique_id(), occupied)
	if path.is_empty():
		printerr("construction drive: no path from ", start, " to ", cell)
	return not path.is_empty() and await _walk_cells(path)


func _feet_cell(player: Node2D) -> Vector2i:
	var feet := player.get_node("CollisionShape2D") as Node2D
	return _map.local_to_map(_map.to_local(feet.global_position))


func _walk_cells(path: Array) -> bool:
	for waypoint: Vector2i in path:
		if not await Walk.walk(self, _map, hero(), waypoint):
			await snapshot("blocked-route")
			return false
	return true


func _pick(tool: BuildPlacement.Tool, taps := 2) -> void:
	await click(BUILDINGS)
	await _choose_building(tool, taps)


func _drag_to(cell: Vector2i) -> void:
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var center := root.get_visible_rect().get_center()
	var origin := _map.local_to_map(_map.to_local(interaction.to_world(center)))
	var finger := root.get_final_transform() * (center + Vector2(0, -48))
	await BuildDrag.drag_touch(self, finger, finger + _window_cell(cell) - _window_cell(origin))


func _window_cell(cell: Vector2i) -> Vector2:
	return to_window(_map, _map.map_to_local(cell))
