## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const BUILDINGS := "CanvasLayer1/BuildingsButton"
const PROMPT := "CanvasLayer1/DemolishPrompt"
const CANCEL := PROMPT + "/Actions/Cancel"


func run() -> void:
	if not await start_session():
		return
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var opening_wood := inventory.count_of(Inventory.WOOD)
	await grant_resources("AddWood")
	if not await wait_until(
		func() -> bool: return inventory.count_of(Inventory.WOOD) == opening_wood + 100, 5.0
	):
		_fail("demolish: wood grant did not arrive")
		return
	var initial := inventory.count_of(Inventory.WOOD)
	await hold("ui_down", 12)
	var anchor: Variant = tower_anchor(map, interaction)
	if anchor == null:
		printerr("demolish: no reachable tower site by the starting castle")
		done(false)
		return

	step("place a tower through Buildings")
	await click(BUILDINGS)
	await snapshot("demolish-control")
	await _choose_building(BuildPlacement.Tool.TOWER)
	var center := root.get_visible_rect().get_center()
	var start_cell := map.local_to_map(map.to_local(interaction.to_world(center)))
	var target := to_window(map, map.map_to_local(anchor))
	var origin := to_window(map, map.map_to_local(start_cell))
	var finger := root.get_final_transform() * (center + Vector2(0, -64))
	await BuildDrag.drag_touch(self, finger, finger + target - origin)
	if not await wait_until(
		func() -> bool:
			return has_tower(map) and inventory.count_of(Inventory.WOOD) == initial - 24,
		5.0
	):
		printerr("demolish: placing the tower failed")
		done(false)
		return
	await demonstrate_demolition(map, interaction, inventory, anchor, initial)


func demonstrate_demolition(
	map: TileMap, interaction: Interaction, inventory: Inventory, anchor: Vector2i, initial: int
) -> void:
	await click(TOOL_BUTTON)
	var started_in_sword := interaction.mode == Interaction.Mode.COMBAT

	step("arm Demolish from Sword with one tap on the side control")
	await arm_demolish()
	var prompt := current_scene.get_node_or_null(PROMPT) as PanelContainer
	var radial := current_scene.get_node(BuildPlacement.RADIAL_PATH) as RadialMenu
	var target := map.get_global_transform_with_canvas() * map.map_to_local(anchor)
	if (
		not started_in_sword
		or prompt == null
		or radial.visible
		or not _edge_control_is_clear(PROMPT, target)
		or not _edge_control_is_clear(CANCEL, target)
	):
		printerr("demolish: expected one tap from Sword to close Buildings and show the hint")
		await snapshot("demolish-arm-failed")
		done(false)
		return
	await snapshot("demolish-armed")

	step("cancel and verify that tapping the tower leaves it standing")
	var cancel := current_scene.get_node(CANCEL) as Button
	await BuildDrag.drag_touch(
		self, to_window(cancel, cancel.size / 2.0), to_window(cancel, cancel.size / 2.0)
	)
	await tap_cell(anchor)
	if prompt.visible or not has_tower(map) or inventory.count_of(Inventory.WOOD) != initial - 24:
		done(false)
		return

	step("arm again and drag off the tower to abort the press")
	await arm_demolish()
	var at := to_window(map, map.map_to_local(anchor))
	await BuildDrag.drag_touch(
		self, at, at + root.get_final_transform().basis_xform(Vector2(24, 0))
	)
	if not has_tower(map) or inventory.count_of(Inventory.WOOD) != initial - 24:
		done(false)
		return

	step("touch the tower, hold through a slight slip, and lift to remove it")
	var preview := [false]
	await BuildDrag.drag_touch(
		self,
		at,
		at + root.get_final_transform().basis_xform(Vector2(8, 0)),
		func() -> void:
			preview[0] = (
				_edge_control_is_clear("CanvasLayer1/BuildTargetStrip", target)
				and _edge_control_is_clear(PROMPT, target)
				and interaction.build.cells.has(anchor)
				and interaction.build.cost == 12
				and interaction.build.reasons.is_empty()
				and has_tower(map)
			)
			await snapshot("demolish-targeted")
	)
	var removed := await wait_until(
		func() -> bool:
			return not has_tower(map) and inventory.count_of(Inventory.WOOD) == initial - 12,
		5.0
	)
	await snapshot("demolish-gone")
	done(preview[0] and removed)


func start_session() -> bool:
	return await start_game()


func arm_demolish() -> void:
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.DEMOLISH, 1)


func tower_anchor(map: TileMap, interaction: Interaction) -> Variant:
	var placer := ConstructionPlacer.new(map)
	var origin := map.local_to_map(map.to_local(hero().global_position))
	for radius in range(2, 6):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell := origin + Vector2i(dx, dy)
				var viewport_pos := (
					interaction.get_canvas_transform() * interaction.cell_center(cell)
				)
				if (
					interaction.in_reach(cell)
					and not interaction.touch_on_hud(viewport_pos)
					and placer.can_place_geometry(BuildCosts.TOWER, [cell]).is_empty()
				):
					return cell
	return null


func has_tower(map: TileMap) -> bool:
	for placement in map.placed_structures().values():
		if placement["name"] == BuildCosts.NAMED_STRUCTURES[BuildCosts.TOWER]:
			return true
	return false
