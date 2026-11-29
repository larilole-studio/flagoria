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
	await click("CanvasLayer1/BuildPicker/WallButton")
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	var gate := _find_run(map, origin)
	if gate == Vector2i.MAX:
		printerr("wall_gate: no clear two-piece run from ", origin)
		done(false)
		return
	var finger := root.get_final_transform() * (center + Vector2(-60, -64))
	var offset := to_window(map, map.map_to_local(gate)) - to_window(map, map.map_to_local(origin))
	step("build two palisade blocks through the Wall tool")
	await BuildDrag.drag_touch(self, finger, finger + offset)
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


func _find_run(map: TileMap, origin: Vector2i) -> Vector2i:
	var placer := ConstructionPlacer.new(map)
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var first: Vector2i = origin + direction
		var last: Vector2i = first + direction
		if placer.can_place_geometry(BuildCosts.WALL_BLOCK, [first, last]).is_empty():
			return last
	return Vector2i.MAX
