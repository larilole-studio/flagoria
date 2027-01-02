## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const POPUP := "CanvasLayer1/ProductionLevel"
const WARP_MENU := POPUP + "/Rows/CastleTravel"

var _origin: Vector2i
var _destination: Vector2i
var _map: TileMap
var _player: CharacterBody2D


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	_player = hero()
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	await grant_resources()
	await tap_key(KEY_3)
	if not _stage() or not await _level_and_visit():
		done(false)
		return
	done(await _channel_and_refusals())


func _stage() -> bool:
	var centre := WalkCells.cell_at(_map, _player)
	_origin = centre + Vector2i(-5, -2)
	_destination = centre + Vector2i(4, -2)
	var placed: int = (
		_map
		. replace_structures(
			[
				["castle", 1, _origin, 0, 1, true, 80, 4, 1],
				["castle", 1, _destination, 0, 2, false, 85, 5],
			]
		)
	)
	var clock: Node = root.get_node("DayNight")
	clock.match_seconds = 700.0
	var travel: CastleTravel = current_scene.get_node("World/CastleTravel")
	(
		travel
		. restore_state(
			{
				"gates":
				{
					WorldSave.cell_key(_origin): [1, 0.0],
					WorldSave.cell_key(_destination): [1, 0.0],
				}
			}
		)
	)
	return placed == 2


func _level_and_visit() -> bool:
	step("inspect the level requirement at the origin")
	if not await _approach(_origin):
		return false
	await tap_cell(_origin)
	if not await _await_control(WARP_MENU + "/ShowTravel", true):
		return false
	await snapshot("warp-level-refusal")
	step("buy level six at the origin")
	await click(POPUP + "/Rows/Upgrade")
	if not await _show_routes() or not await _status_contains("on foot"):
		return false
	if not await _check_travel_bounds(7):
		return false
	await snapshot("warp-unvisited-refusal")
	step("walk to the other castle and back")
	return await _approach(_destination) and await _approach(_origin)


func _channel_and_refusals() -> bool:
	await tap_cell(_origin)
	if not await _show_routes():
		return false
	step("start a warp and interrupt it by walking")
	await click(WARP_MENU + "/Actions/Warp")
	if not await _status_contains("Warping"):
		return false
	await snapshot("warp-channel")
	if not await WalkCells.follow(self, _map, _player, _origin + Vector2i.ONE):
		return false
	if not await _status_contains("Movement interrupted"):
		return false
	await snapshot("warp-interrupted")
	return await _complete_channel()


func _complete_channel() -> bool:
	step("return to the origin and complete an uninterrupted channel")
	if not await _approach(_origin):
		return false
	await tap_cell(_origin)
	if not await _show_routes() or not await _await_control(WARP_MENU + "/Actions/Warp", false):
		return false
	await click(WARP_MENU + "/Actions/Warp")
	var arrived := await wait_until(
		func() -> bool: return WalkCells.cell_at(_map, _player) == _destination + Vector2i.DOWN,
		13.0
	)
	if not arrived:
		return false
	await snapshot("warp-arrival")
	return await _check_destination_refusals()


func _check_destination_refusals() -> bool:
	step("open the destination castle and inspect the cooldown")
	await tap_cell(_destination)
	if not await _show_routes() or not await _status_contains("cooldown"):
		return false
	await snapshot("warp-cooldown-refusal")
	var siege: Node = current_scene.get_node_or_null("World/SiegeWindows")
	if siege == null:
		return false
	var clock: Node = root.get_node("DayNight")
	siege.restore({"deadlines": {WorldSave.cell_key(_origin): clock.match_seconds + 1800.0}})
	if not await _status_contains("during a siege"):
		return false
	await snapshot("warp-siege-refusal")
	return await _check_travel_bounds(6)


func _check_travel_bounds(actions: int) -> bool:
	var popup := current_scene.get_node(POPUP) as WorldTooltip
	var original := root.size
	var ok := true
	for viewport in [
		Vector2i(1920, 1080),
		Vector2i(2400, 1080),
		Vector2i(960, 540),
		Vector2i(1080, 1920),
		original
	]:
		root.size = viewport
		await process_frame
		await process_frame
		ok = Bounds.check(self, popup, actions) and ok
	return ok


func _approach(anchor: Vector2i) -> bool:
	return await WalkCells.follow(self, _map, _player, anchor + Vector2i.DOWN)


func _show_routes() -> bool:
	if not await _await_control(WARP_MENU + "/ShowTravel", false):
		return false
	var routes := current_scene.get_node(WARP_MENU + "/Actions/Warp") as Button
	if not routes.is_visible_in_tree():
		await click(WARP_MENU + "/ShowTravel")
	return await wait_until(routes.is_visible_in_tree, 3.0)


func _await_control(path: String, disabled: bool) -> bool:
	var button := current_scene.get_node(path) as Button
	return await wait_until(
		func() -> bool: return button.is_visible_in_tree() and button.disabled == disabled, 3.0
	)


func _status_contains(message: String) -> bool:
	var status := current_scene.get_node(WARP_MENU + "/TravelStatus") as Label
	var reached := await wait_until(
		func() -> bool: return status.visible and message in status.text, 4.0
	)
	if not reached:
		printerr("Castle Warp expected ", message, " but showed ", status.text)
	return reached
