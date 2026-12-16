## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const CastleFixture := preload("res://.cursor/skills/verify-flagoria/bin/castle_fixture.gd")
const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const GRASS := [TileCatalog.GRASS_A, TileCatalog.GRASS_B, TileCatalog.GRASS_C, TileCatalog.GRASS_D]
const DARK := [TileCatalog.SWAMP, TileCatalog.SWAMP_SPECIAL]
const SHORE := &"castle-beside-water"


func run() -> void:
	if not await start_game():
		return
	await grant_resources()
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var player := hero() as CharacterBody2D
	var feet := player.get_node("CollisionShape2D") as CollisionShape2D
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var castle := StructurePlacer.load_named("castle")
	if (
		not CastleFixture.stage_tower(map, current_scene.get_node("World/DefenseUpgrades"))
		or not CastleFixture.stage_squad(map, current_scene.get_node("World/Soldiers"))
	):
		printerr("castle native ground: could not stage the tower and squad")
		done(false)
		return
	if interaction.mode != Interaction.Mode.INTERACT:
		await toggle_mode()
	for label: StringName in [&"castle-on-grass", &"castle-on-dark-ground", SHORE]:
		step(label)
		var from := map.local_to_map(map.to_local(feet.global_position))
		var site := _find_site(map, castle, from, label)
		if site.is_empty():
			printerr("castle native ground: no reachable site for ", label)
			done(false)
			return
		for cell: Vector2i in site.route:
			if not await WalkCells.walk(self, map, player, cell):
				done(false)
				return
		await grant_resources()
		if not await _place_and_capture(map, interaction, castle, site.anchor, label):
			done(false)
			return
	done(true)


func _find_site(map: TileMap, castle: Structure, from: Vector2i, label: StringName) -> Dictionary:
	for radius in range(1, 81):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var anchor := from + Vector2i(x, y)
				if not _matches_ground(map, castle, anchor, label):
					continue
				if not map.can_place_structure(castle, anchor).is_empty():
					continue
				for dx in [0, -2, 2]:
					var stand := anchor + Vector2i(dx, 2)
					var route := WalkCells.route(
						map, from, stand, get_multiplayer().get_unique_id()
					)
					if not route.is_empty():
						return {"anchor": anchor, "route": route.slice(1)}
	return {}


func _matches_ground(map: TileMap, castle: Structure, anchor: Vector2i, label: StringName) -> bool:
	var plot := Rect2i(anchor - castle.anchor, castle.size)
	if label == SHORE:
		for y in range(plot.position.y, plot.end.y):
			if map.is_open_sea(Vector2i(plot.position.x - 1, y)):
				return true
			if map.is_open_sea(Vector2i(plot.end.x, y)):
				return true
		return false
	var tiles := GRASS if label == &"castle-on-grass" else DARK
	if map.predict_cell(anchor)[0] not in tiles:
		return false
	for cell: Vector2i in StructurePlacer.footprint(castle, anchor):
		if map.predict_cell(cell)[0] not in tiles:
			return false
	return true


func _place_and_capture(
	map: TileMap, interaction: Interaction, castle: Structure, anchor: Vector2i, label: StringName
) -> bool:
	var before := {}
	for cell: Vector2i in StructurePlacer.footprint(castle, anchor):
		before[cell] = map.get_cell_atlas_coords(0, cell)
	if interaction.build.tool != BuildPlacement.Tool.CASTLE:
		await click("CanvasLayer1/BuildingsButton")
		await _choose_building(BuildPlacement.Tool.CASTLE)
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	if interaction.build.has_pointer_origin():
		origin = interaction.build.cost_cell
	var start := root.get_final_transform() * (center + Vector2(0, 64))
	var delta := to_window(map, map.map_to_local(anchor)) - to_window(map, map.map_to_local(origin))
	await BuildDrag.drag_touch(self, start, start + delta)
	if map.structure_placement_at(anchor).get("name") != "castle":
		printerr("castle native ground: placement failed at ", anchor)
		return false
	for cell: Vector2i in before:
		if map.get_cell_atlas_coords(0, cell) != before[cell]:
			printerr("castle native ground: placement changed ground at ", cell)
			return false
	match label:
		&"castle-on-grass":
			await snapshot("castle-on-grass")
		&"castle-on-dark-ground":
			await snapshot("castle-on-dark-ground")
		SHORE:
			await snapshot("castle-beside-water")
	return true
