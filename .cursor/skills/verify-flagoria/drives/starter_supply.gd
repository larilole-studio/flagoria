extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")


func run() -> void:
	step("Host a fresh default Home Island")
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var rock: Variant = map.starter_rock
	if rock == null or not map.has_live_rock(rock):
		printerr("starter supply: expected a live rock on seed 42")
		done(false)
		return
	await snapshot("starter-supply")

	step("Aim the mine preview next to the live rock")
	var placer := ConstructionPlacer.new(map)
	var site: Variant = null
	for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var anchor: Vector2i = rock + offset
		if (
			interaction.in_reach(anchor)
			and placer.can_place_geometry(BuildCosts.MINE, [anchor]).is_empty()
		):
			site = anchor
			break
	if site == null:
		printerr("starter supply: no legal mine anchor in reach of the gate")
		done(false)
		return
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.MINE)
	var build := interaction.build
	var center := root.get_visible_rect().get_center()
	var origin := build.cost_cell
	var start := root.get_final_transform() * (center + Vector2(-60, -64))
	var delta := to_window(map, map.map_to_local(site)) - to_window(map, map.map_to_local(origin))
	var preview := [false]
	await BuildDrag.drag_touch(
		self,
		start,
		start + delta,
		func() -> void:
			preview[0] = build.cost_cell == site and build.reasons == [BuildCosts.NOT_ENOUGH_WOOD]
			await snapshot("starter-mine-preview")
	)
	if not preview[0]:
		printerr("starter supply: the mine preview did not show a wood shortage at the legal site")
	done(preview[0])
