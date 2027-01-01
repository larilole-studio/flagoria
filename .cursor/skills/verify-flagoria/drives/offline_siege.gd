## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const OwnedState := preload("res://Scripts/net/owned_state.gd")
const POPUP := "CanvasLayer1/ProductionLevel"
const ACTION := POPUP + "/Rows/DeclareSiege"


func run() -> void:
	if not await start_game():
		return
	root.size = Vector2i(960, 540)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var sieges: SiegeWindows = current_scene.get_node("World/SiegeWindows")
	var castles: Array = map.structures_for_sync(true).filter(
		func(row: Array) -> bool: return row[0] == "castle" and row[1] == 1 and row[5]
	)
	if castles.is_empty():
		done(false)
		return
	var anchor: Vector2i = castles[0][2]
	var popup: WorldTooltip = current_scene.get_node(POPUP)
	var action: Button = current_scene.get_node(ACTION)
	step("open the home castle menu in Interact mode")
	await tap_key(KEY_3)
	await tap_cell(anchor)
	if not await wait_until(func() -> bool: return action.is_visible_in_tree(), 3.0):
		done(false)
		return
	await snapshot("home-siege-declaration")
	step("declare the 30-minute siege window through the home castle menu")
	await click(ACTION)
	if not await wait_until(
		func() -> bool: return sieges.is_active(anchor) and action.disabled, 3.0
	):
		printerr("offline_siege: castle menu click did not open a window")
		done(false)
		return
	await snapshot("home-siege-window-open")
	if not await _bounds(popup):
		done(false)
		return
	step("load a dormant-owner fixture with no declared window and approach in Combat mode")
	sieges.restore({})
	OwnedState.rebind_world(current_scene.get_node("World"), 1, OwnedState.FIRST_DORMANT_OWNER)
	await tap_key(KEY_1)
	await hold("ui_up", 12)
	await snapshot("dormant-home-protected")
	done(true)


func _bounds(popup: WorldTooltip) -> bool:
	var original := root.size
	var passed := true
	for size in [
		Vector2i(1920, 1080),
		Vector2i(2400, 1080),
		Vector2i(960, 540),
		Vector2i(1080, 1920),
		original
	]:
		root.size = size
		await process_frame
		await process_frame
		passed = Bounds.check(self, popup, 4) and passed
	return passed
