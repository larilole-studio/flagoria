extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42
## Pick upright buildings, then turn a barracks once with the bottom Rotate disc.

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const STRIP := "CanvasLayer1/BuildTargetStrip"
const ROTATE_BTN := "CanvasLayer1/FootprintRotateButton"


func run() -> void:
	if not await start_game():
		return
	await grant_resources()
	await toggle_mode()
	var captures := {
		BuildPlacement.Tool.CASTLE: func() -> void: await snapshot("castle"),
		BuildPlacement.Tool.MINE: func() -> void: await snapshot("mine"),
		BuildPlacement.Tool.SAWMILL: func() -> void: await snapshot("sawmill"),
		BuildPlacement.Tool.BARRACKS: func() -> void: await snapshot("barracks-0"),
	}
	var before: Array[Vector2i] = []
	for tool: BuildPlacement.Tool in captures:
		step("preview " + BuildToolRow.tip(tool))
		await _pick(tool)
		before = await _capture(tool, 0, captures[tool])
		if before.is_empty():
			done(false)
			return

	step("rotate barracks once")
	await _pick(BuildPlacement.Tool.BARRACKS)
	await click(ROTATE_BTN)
	var after := await _capture(
		BuildPlacement.Tool.BARRACKS, 1, func() -> void: await snapshot("barracks-1")
	)
	done(not after.is_empty() and after != before)


func _pick(tool: BuildPlacement.Tool) -> void:
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(tool)


func _capture(tool: BuildPlacement.Tool, turns: int, save_preview: Callable) -> Array[Vector2i]:
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var rotate: Control = current_scene.get_node(ROTATE_BTN)
	var strip: Control = current_scene.get_node(STRIP)
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	var offset := Vector2i(-7, -7) if tool == BuildPlacement.Tool.BARRACKS else Vector2i(-7, 7)
	var target := origin + offset
	var delta := to_window(map, map.map_to_local(target)) - to_window(map, map.map_to_local(origin))
	var finger_offset := Vector2(0, 80) if tool == BuildPlacement.Tool.BARRACKS else Vector2(0, -80)
	var finger := root.get_final_transform() * (center + finger_offset)
	var captured: Array[Vector2i] = []
	await BuildDrag.drag_touch(
		self,
		finger,
		finger + delta,
		func() -> void:
			var build := interaction.build
			var can_rotate := tool == BuildPlacement.Tool.BARRACKS
			var quote_at_bottom := strip.position.y > center.y
			if (
				build.tool != tool
				or build.cost_cell != target
				or build.footprint_rotation != turns
				or rotate.visible != can_rotate
				or (can_rotate and not _edge_control_is_clear(ROTATE_BTN, build.cost_viewport))
				or not _edge_control_is_clear(STRIP, build.cost_viewport, quote_at_bottom)
			):
				printerr(
					(
						"footprint_rotation: unexpected preview for %s at %s"
						% [BuildToolRow.tip(tool), build.cost_cell]
					)
				)
				return
			captured.assign(build.cells)
			await save_preview.call()
	)
	return captured
