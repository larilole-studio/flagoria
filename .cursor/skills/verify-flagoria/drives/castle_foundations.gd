extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Walk to a seeded foundation, claim its flag, and finish the castle through its popup.

const Fixture := preload("res://tests/helpers/ruin_fixture.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const POPUP := "CanvasLayer1/FoundationFinish"
const FINISH := POPUP + "/Rows/Finish"
const PRICE := Vector2i(40, 30)
const APPROACH := [Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT]


func host_from_menu() -> void:
	await click(WORLDS_BUTTON)
	await _lower_mob_rate()
	await click(NEW_WORLD_BUTTON)


func run() -> void:
	root.size = Vector2i(960, 540)
	root.get_node("MapGen").store_draft(Fixture.params(44))
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var home := StartCastle.home_anchor(map, 1)
	var foundation := Fixture.nearest_foundation(map)
	if foundation.is_empty():
		_fail("foundation drive: the seeded world has no foundation")
		return
	if not await _claim(map, foundation):
		return
	done(await _finish(map, foundation, home))


func _claim(map: TileMap, foundation: Dictionary) -> bool:
	var anchor: Vector2i = foundation.anchor
	var approach: Vector2i = APPROACH[foundation.get("rotation", 0)]
	step("walk from home to the neutral foundation")
	Input.action_press("run")
	var arrived := await Walk.follow(self, map, hero(), anchor + approach * 3)
	Input.action_release("run")
	if not arrived or map.structure_placement_at(anchor).get("owner") != 0:
		return _fail("foundation drive: the neutral flag approach was blocked")
	await snapshot("neutral-foundation")
	step("hold the flag until the claim completes")
	if not await Walk.walk(self, map, hero(), anchor + approach):
		return _fail("foundation drive: could not reach capture range")
	var capture := current_scene.get_node("World/TowerCapture") as TowerCapture
	if not await wait_until(
		func() -> bool: return capture.progress.get(foundation.id, {}).get("progress", 0.0) >= 1.5,
		4.0
	):
		return _fail("foundation drive: capture did not begin")
	await snapshot("claiming-foundation")
	if not await wait_until(
		func() -> bool: return map.structure_placement_at(anchor).get("owner") == 1, 8.0
	):
		return _fail("foundation drive: the claim did not finish")
	return true


func _finish(map: TileMap, foundation: Dictionary, home: Vector2i) -> bool:
	var anchor: Vector2i = foundation.anchor
	step("open the unfinished castle action")
	await tap_key(KEY_1)
	await tap_cell(anchor)
	var popup: WorldTooltip = current_scene.get_node(POPUP)
	var button: Button = current_scene.get_node(FINISH)
	if not await wait_until(button.is_visible_in_tree, 3.0) or not button.disabled:
		return _fail("foundation drive: expected a visible disabled finish action")
	await snapshot("foundation-shortage")
	if not await _fits_viewports(popup):
		return _fail("foundation drive: finish action did not fit the tested viewports")
	step("fund the work through Admin and finish the castle")
	await grant_resources()
	await tap_cell(anchor)
	if not await wait_until(func() -> bool: return popup.visible and not button.disabled, 3.0):
		return _fail("foundation drive: funding did not enable the finish action")
	await snapshot("foundation-ready")
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var before := BuildCosts.balance(inventory)
	await click(FINISH)
	var castle: Dictionary = map.structure_placement_at(anchor)
	if (
		castle.get("name") != "castle"
		or castle.get("anchor") != anchor
		or castle.get("rotation", 0) != foundation.get("rotation", 0)
		or castle.get("owner") != 1
		or castle.get("start_castle", false)
		or StartCastle.home_anchor(map, 1) != home
		or BuildCosts.balance(inventory) != before - PRICE
	):
		return _fail("foundation drive: the finished castle, home or charge was incorrect")
	await snapshot("finished-castle")
	return true


func _fits_viewports(popup: WorldTooltip) -> bool:
	var original := root.size
	var fits := true
	for size in [
		Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(960, 540), Vector2i(1080, 1920)
	]:
		root.size = size
		await process_frame
		await process_frame
		fits = root.size == size and fits
		var viewport := popup.get_viewport_rect()
		for corner in [viewport.position, viewport.end]:
			popup.place_at(corner)
			fits = Bounds.check(self, popup, 1) and fits
	root.size = original
	await process_frame
	await process_frame
	return fits
