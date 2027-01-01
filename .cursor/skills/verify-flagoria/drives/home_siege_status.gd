## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const OwnedState := preload("res://Scripts/net/owned_state.gd")
const POPUP := "CanvasLayer1/ProductionLevel"
const FULL := "Protected: 12 of 12 raid damage left"
const PARTIAL := "Protected: 5 of 12 raid damage left"


func run() -> void:
	if not await start_game():
		return
	root.size = Vector2i(960, 540)
	var world := current_scene.get_node("World")
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var popup: WorldTooltip = current_scene.get_node(POPUP)
	var status: Label = popup.get_node("Rows/SiegeStatus")
	var sieges: SiegeWindows = world.get_node("SiegeWindows")
	var health: BuildingHealth = world.get_node("BuildingHealth")
	var castles: Array = map.structures_for_sync(true).filter(
		func(row: Array) -> bool: return row[0] == "castle" and row[1] == 1 and row[5]
	)
	if castles.is_empty():
		done(false)
		return
	var anchor: Vector2i = castles[0][2]
	var castle_id: int = castles[0][4]
	step("tap the home castle in Interact mode and observe an incoming attack")
	await tap_key(KEY_3)
	await tap_cell(anchor)
	if (
		not popup.visible
		or not health.host_damage(castle_id, 1, 2)
		or not await _status_is(status, "Under siege: 30:00 left, castle can be captured")
	):
		done(false)
		return
	await snapshot("home-castle-under-siege")
	if (
		not await _status_is(status, "Under siege: 29:59 left, castle can be captured")
		or not await _bounds(popup)
	):
		done(false)
		return

	step("keep the popup open while the owner goes offline and the siege expires")
	var dormant := OwnedState.FIRST_DORMANT_OWNER
	OwnedState.rebind_world(world, 1, dormant)
	var clock := root.get_node("DayNight")
	sieges.restore({"deadlines": {WorldSave.cell_key(anchor): clock.match_seconds + 0.5}})
	if (
		not await _status_is(status, "Under siege: 00:01 left, castle can be captured")
		or not await _status_is(status, FULL)
	):
		done(false)
		return
	step("observe the shared budget after a perimeter raid, then tap the protected home again")
	sieges.perimeter_damage(dormant, anchor + Vector2i.DOWN, 7, 10)
	if not await _status_is(status, PARTIAL):
		done(false)
		return
	await tap_cell(anchor)
	var passed := await _status_is(status, PARTIAL)
	if passed:
		await snapshot("home-castle-protected")
	done(passed)


func _status_is(status: Label, expected: String) -> bool:
	if await wait_until(
		func() -> bool: return status.is_visible_in_tree() and status.text == expected, 3.0
	):
		return true
	printerr("home_siege_status: expected %s, got %s" % [expected, status.text])
	return false


func _bounds(popup: WorldTooltip) -> bool:
	var original := root.size
	var passed := true
	var actions := 3 if popup.has_node("Rows/DeclareSiege") else 2
	for size in [Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(1080, 1920), original]:
		root.size = size
		await process_frame
		await process_frame
		passed = Bounds.check(self, popup, actions) and passed
	return passed
