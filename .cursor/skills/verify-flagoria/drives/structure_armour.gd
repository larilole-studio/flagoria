## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const POPUP := "CanvasLayer1/ProductionLevel"
const ACTION := POPUP + "/Rows/Upgrade"


func run() -> void:
	if not await start_game():
		return
	await grant_resources()
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var player := hero() as CharacterBody2D
	var center := WalkCells.cell_at(map, player)
	var castle := center + Vector2i(4, -2)
	var barracks := center + Vector2i(4, 6)
	var rows := [
		["castle", 1, castle + Vector2i(-9, 0), 0, 1, true, 180, null, 1],
		["castle", 1, castle],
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
	if (
		not await _buy_at(map, player, castle, "Castle")
		or not await _buy_at(map, player, barracks, "Barracks")
	):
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
	step("compare level one on the left with level two on the right")
	current_scene.get_node("CanvasLayer1").hide()
	var camera := Camera2D.new()
	camera.zoom = Vector2(1.05, 1.05)
	current_scene.add_child(camera)
	camera.global_position = map.to_global(map.map_to_local(center + Vector2i(0, -1)))
	camera.make_current()
	await snapshot("castle-barracks-levels")
	done(true)


func _buy_at(map: TileMap, player: CharacterBody2D, cell: Vector2i, title: String) -> bool:
	step("walk to the %s and buy level two" % title)
	var popup: WorldTooltip = current_scene.get_node(POPUP)
	var button: Button = current_scene.get_node(ACTION)
	var stand := cell + Vector2i(0, 3)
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
	if not Bounds.check(self, popup, 1):
		return false
	await click(ACTION)
	if map.structure_placement_at(cell).get("upgrade_level") != 1 or button.text != "Forge armour":
		printerr("armour upgrade: level two did not unlock the forge at ", title)
		return false
	return Bounds.check(self, popup, 1)
