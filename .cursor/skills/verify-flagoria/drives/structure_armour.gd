## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const POPUP := "CanvasLayer1/ProductionLevel"
const ACTION := POPUP + "/Rows/Upgrade"
const GARRISON := POPUP + "/Rows/GarrisonUpgrade"


func run() -> void:
	if not await start_game():
		return
	await grant_resources()
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var player := hero() as CharacterBody2D
	var center := WalkCells.cell_at(map, player)
	var citadel := center + Vector2i(4, -2)
	var keep := citadel + Vector2i(-9, 0)
	var original := keep + Vector2i(-9, 0)
	var barracks := center + Vector2i(4, 6)
	var rows := [
		["castle", 1, original, 0, 1, true, 60, null, 1],
		["castle", 1, keep, 0, 2, false, 80, 4],
		["castle", 1, citadel, 0, 3, false, 105, 9],
		["barracks", 1, barracks + Vector2i(-9, 0)],
		["barracks", 1, barracks],
	]
	if map.replace_structures(rows) != rows.size():
		done(false)
		return
	var clock := root.get_node("DayNight")
	clock.set_process(false)
	clock.seek_phase("day")
	await tap_key(KEY_3)
	if not await _buy_castle_tiers(map, player, keep, citadel):
		done(false)
		return
	await snapshot("citadel-upgrade")
	if not await _buy_at(map, player, barracks, "Barracks", 2, 1):
		done(false)
		return
	step("forge a shield heart at the upgraded Barracks")
	await click(ACTION)
	var health := player.get_node("Health") as PlayerHealth
	if health.armour != 2:
		_fail("armour forge: shield heart did not appear")
		return
	await snapshot("barracks-forge")

	for gate in [barracks + Vector2i(-9, 0), barracks]:
		var wall: Vector2i = gate + Vector2i.LEFT
		if map.get_cell_source_id(1, wall) < 0 or map.get_cell_alternative_tile(1, wall) != 0:
			_fail("armour upgrade: Barracks wall art is missing")
			return
	step("compare level 1, 6, and 11 castles from left to right")
	current_scene.get_node("CanvasLayer1").hide()
	var camera := Camera2D.new()
	camera.zoom = Vector2(1.05, 1.05)
	current_scene.add_child(camera)
	camera.global_position = map.to_global(map.map_to_local(keep + Vector2i(0, -2)))
	camera.make_current()
	await snapshot("castle-tiers")
	done(true)


func _buy_castle_tiers(
	map: TileMap, player: CharacterBody2D, keep: Vector2i, citadel: Vector2i
) -> bool:
	return (
		await _buy_at(map, player, keep, "Castle", 6, 2)
		and CastleProgression.tier_perks(map.structure_placement_at(keep)) == Vector2i(1, 0)
		and await _buy_at(map, player, citadel, "Castle", 11, 2)
		and CastleProgression.tier_perks(map.structure_placement_at(citadel)) == Vector2i(1, 1)
	)


func _buy_at(
	map: TileMap, player: CharacterBody2D, cell: Vector2i, title: String, level: int, actions: int
) -> bool:
	step("walk to the %s and buy level %d" % [title, level])
	var popup: WorldTooltip = current_scene.get_node(POPUP)
	var button: Button = current_scene.get_node(ACTION)
	# The third row is close enough to the other Barracks to open its training panel.
	var stand := cell + Vector2i(0, 2 if title == "Castle" else 3)
	if not await WalkCells.follow(self, map, player, stand):
		printerr(
			"armour upgrade: no route to ",
			title,
			" at ",
			cell,
			" from ",
			WalkCells.cell_at(map, player)
		)
		return false
	await tap_cell(cell)
	if not await wait_until(func() -> bool: return popup.visible and not button.disabled, 3.0):
		printerr("armour upgrade: no available upgrade for ", title)
		return false
	var choosing := title == "Castle"
	var bounds_ok := false
	if choosing:
		await snapshot("castle-level-%d-choice" % level)
		bounds_ok = await _check_castle_bounds(popup, actions + 2)
	else:
		bounds_ok = Bounds.check(self, popup, actions)
	if not bounds_ok:
		return false
	if choosing:
		var choice := current_scene.get_node(GARRISON if level == 11 else ACTION) as Button
		await _click_castle_choice(choice)
	else:
		await click(ACTION)
	if map.structure_placement_at(cell).get("upgrade_level") != level - 1:
		printerr("armour upgrade: ", title, " did not reach level ", level)
		return false
	if title == "Barracks" and button.text != "Forge armour":
		printerr("armour upgrade: level two did not unlock the Barracks forge")
		return false
	return Bounds.check(self, popup, actions + int(choosing))


func _check_castle_bounds(popup: WorldTooltip, actions: int) -> bool:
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


func _click_castle_choice(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event, true)
		await process_frame
