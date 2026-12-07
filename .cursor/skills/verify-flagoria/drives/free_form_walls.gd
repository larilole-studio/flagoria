## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const HUD := "CanvasLayer1/"
const WALL_ACTION := HUD + "WallAction"
const STRIP := HUD + "BuildTargetStrip"


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	await grant_resources()
	await hold("ui_down", 12)
	await toggle_mode()
	await click(HUD + "BuildingsButton")
	await _choose_building(BuildPlacement.Tool.WALL)
	var run_cells := _site(interaction, map)
	if run_cells.size() != 3:
		printerr("free_form_walls: no supported three-cell site in reach")
		done(false)
		return
	var starter := run_cells[0]
	var direction := run_cells[1] - starter
	var end := to_window(map, map.map_to_local(starter))
	var from := to_window(map, map.map_to_local(starter + direction * 3))
	var wood := inventory.count_of(Inventory.WOOD)
	var positioning := [false]
	step("drag to position the starter")
	await BuildDrag.drag_touch(
		self,
		from,
		end,
		func() -> void:
			positioning[0] = (
				interaction.build.cells == [starter]
				and interaction.build.cost == 2
				and _edge_control_is_clear(STRIP, interaction.build.cost_viewport)
				and _edge_control_is_clear(WALL_ACTION, interaction.build.cost_viewport)
			)
			await snapshot("position-drag")
	)
	if not positioning[0] or map.has_wall(starter) or inventory.count_of(Inventory.WOOD) != wood:
		printerr("free_form_walls: positioning must quote one tile without spending wood")
		done(false)
		return

	step("place the quoted starter")
	await snapshot("place-ready")
	await _touch_wall_action()
	if (
		not map.has_wall(starter)
		or inventory.count_of(Inventory.WOOD) != wood - 2
		or not _edge_control_is_clear(WALL_ACTION, interaction.build.cost_viewport)
	):
		done(false)
		return
	await snapshot("starter-confirmed")

	step("enable Extend and drag two more blocks from the tip")
	await click(WALL_ACTION)
	var extending := [false]
	await BuildDrag.drag_touch(
		self,
		end,
		to_window(map, map.map_to_local(run_cells[2])),
		func() -> void:
			extending[0] = (
				interaction.build.cells == run_cells.slice(1)
				and interaction.build.cost == 4
				and _edge_control_is_clear(WALL_ACTION, interaction.build.cost_viewport)
			)
			await snapshot("extend-drag")
	)
	if (
		not extending[0]
		or inventory.count_of(Inventory.WOOD) != wood - 6
		or not run_cells.all(func(cell: Vector2i) -> bool: return map.has_wall(cell))
	):
		done(false)
		return

	step("return to Position and try an unsupported starter")
	await click(WALL_ACTION)
	var unsupported := starter + direction * 4
	await tap_cell(unsupported)
	await snapshot("return-to-position")
	var action: Button = current_scene.get_node(WALL_ACTION)
	var refused := (
		action.disabled
		and _edge_control_is_clear(WALL_ACTION, interaction.build.cost_viewport)
		and _edge_control_is_clear(STRIP, interaction.build.cost_viewport)
	)
	await click(WALL_ACTION)
	done(
		(
			refused
			and interaction.build.cells == [unsupported]
			and not interaction.build.reasons.is_empty()
			and not map.has_wall(unsupported)
			and inventory.count_of(Inventory.WOOD) == wood - 6
		)
	)


func _touch_wall_action() -> void:
	var button: Button = current_scene.get_node(WALL_ACTION)
	var at := to_window(button, button.size / 2.0)
	for pressed in [true, false]:
		var contact := InputEventScreenTouch.new()
		contact.position = at
		contact.pressed = pressed
		Input.parse_input_event(contact)
		await process_frame
		await process_frame


func _site(interaction: Interaction, map: TileMap) -> Array[Vector2i]:
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var placer := ConstructionPlacer.new(map)
	for y in range(-4, 5):
		for x in range(-4, 5):
			var first := origin + Vector2i(x, y)
			if (
				not interaction.in_reach(first)
				or not placer.can_place_geometry(BuildCosts.WALL_BLOCK, [first]).is_empty()
			):
				continue
			for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var last := first + direction * 2
				var cells: Array[Vector2i] = [first, first + direction, last]
				if (
					interaction.in_reach(last)
					and placer.can_place_geometry(BuildCosts.WALL_BLOCK, cells).is_empty()
				):
					return cells
	return []
