## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	await grant_resources()
	await hold("ui_down", 12)
	await tap_key(KEY_3)
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.WALL)
	var gate := _find_starter(interaction, map)
	if gate == Vector2i.MAX:
		printerr("wall_gate: no supported starter in reach")
		done(false)
		return
	step("place the palisade starter through the Wall tool")
	var origin := to_window(map, map.map_to_local(interaction.build.cost_cell))
	var target := to_window(map, map.map_to_local(gate))
	await BuildDrag.drag_touch(self, origin, target)
	await click("CanvasLayer1/WallPrompt/Actions/WallAction")
	if not map.has_wall(gate):
		printerr("wall_gate: wall placement failed at ", gate)
		done(false)
		return
	var plain := map.get_cell_atlas_coords(FOLIAGE_LAYER, gate)
	await snapshot("plain-wall")
	step("tap the wall to convert it into a gate")
	await tap_cell(gate)
	var names := [TileCatalog.PALISADE_GATE_H, TileCatalog.PALISADE_GATE_V]
	var made_gate := await wait_until(
		func() -> bool: return map.get_cell_atlas_coords(FOLIAGE_LAYER, gate) in names, 1.0
	)
	await snapshot("gate" if made_gate else "tap-leaves-wall")
	if not made_gate:
		done(false)
		return
	step("tap the gate to restore the wall")
	await tap_cell(gate)
	var restored := await wait_until(
		func() -> bool: return map.get_cell_atlas_coords(FOLIAGE_LAYER, gate) == plain, 1.0
	)
	await snapshot("restored-wall")
	done(restored)


func _find_starter(interaction: Interaction, map: TileMap) -> Vector2i:
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var placer := ConstructionPlacer.new(map)
	for y in range(-3, 4):
		for x in range(-3, 4):
			var cell := origin + Vector2i(x, y)
			if (
				interaction.in_reach(cell)
				and placer.can_place_geometry(BuildCosts.WALL_BLOCK, [cell]).is_empty()
			):
				return cell
	return Vector2i.MAX
