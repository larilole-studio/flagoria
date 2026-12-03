extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")


func run() -> void:
	if not await start_game():
		return
	await grant_resources()
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	if interaction.mode != Interaction.Mode.INTERACT:
		await toggle_mode()
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.BALLISTA)

	var screen_centre := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(screen_centre)))
	var anchor := _placement_site(map, interaction, origin)
	if anchor == origin:
		printerr("ballista: no clear site in reach")
		done(false)
		return

	var before := inventory.count_of(Inventory.STONE)
	var shown := [false]
	var start := root.get_final_transform() * (screen_centre + Vector2(-60, -64))
	var delta := to_window(map, map.map_to_local(anchor)) - to_window(map, map.map_to_local(origin))
	step("preview and place ballista")
	await BuildDrag.drag_touch(
		self,
		start,
		start + delta,
		func() -> void:
			shown[0] = (
				interaction.build.price == Vector2i(0, 14)
				and BuildPreview.firing_range(interaction) == 128.0
			)
			await snapshot("ballista-preview")
	)
	var placement: Dictionary = map.structure_placement_at(anchor)
	var ok: bool = (
		shown[0]
		and placement.get("name") == DefenseStats.BALLISTA
		and inventory.count_of(Inventory.STONE) == before - 14
	)
	if ok:
		await snapshot("ballista-placed")
		ok = await after_place(map, anchor)
	else:
		printerr("ballista: preview, placement or stone charge differed")
	done(ok)


func after_place(_map: TileMap, _anchor: Vector2i) -> bool:
	return true


func _placement_site(map: TileMap, interaction: Interaction, origin: Vector2i) -> Vector2i:
	var placer := ConstructionPlacer.new(map)
	for dx in [3, 4, 5, 2, 1, 0, -1, -2, -3, -4, -5]:
		for dy in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5]:
			var cell := origin + Vector2i(dx, dy)
			if (
				cell != origin
				and interaction.in_reach(cell)
				and placer.can_place_geometry(BuildCosts.BALLISTA, [cell]).is_empty()
			):
				return cell
	return origin
