## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Stage prerequisites independently and build an extra castle through touch input.

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const CastleFixture := preload("res://.cursor/skills/verify-flagoria/bin/castle_fixture.gd")
const WalkCells := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const PRICE := Vector2i(95, 70)
const TOWER := CastleProgression.TOWER_REQUIRED
const SOLDIERS := CastleProgression.SOLDIERS_REQUIRED


func run() -> void:
	if not await start_game():
		return
	await grant_resources()
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var site := _find_site(map)
	if site.is_empty():
		printerr("build_castle: no reachable site")
		done(false)
		return
	for cell: Vector2i in site.route:
		if not await WalkCells.walk(self, map, hero(), cell):
			done(false)
			return
	var anchor: Vector2i = site.anchor
	var count: int = map.placed_structures().size()
	var funds := BuildCosts.balance(inventory)
	step("preview before building a home tower or recruiting soldiers")
	if not await _place(map, interaction, anchor, [TOWER, SOLDIERS], "castle-locked"):
		done(false)
		return
	if map.placed_structures().size() != count or BuildCosts.balance(inventory) != funds:
		printerr("build_castle: locked release changed the world or balance")
		done(false)
		return

	step("stage a level 2 home tower and preview again")
	var footprint := ConstructionPlacer.new(map).footprint_of(BuildCosts.CASTLE, anchor)
	if not CastleFixture.stage_tower(
		map, current_scene.get_node("World/DefenseUpgrades"), footprint
	):
		printerr("build_castle: no qualifying fixture tower")
		done(false)
		return
	if not await _place(map, interaction, anchor, [SOLDIERS], "castle-needs-soldiers"):
		done(false)
		return

	step("stage a five-member squad and place the castle")
	if not CastleFixture.stage_squad(map, current_scene.get_node("World/Soldiers")):
		printerr("build_castle: could not stage the squad")
		done(false)
		return
	await grant_resources()
	funds = BuildCosts.balance(inventory)
	if not await _place(map, interaction, anchor, [], "castle-ready"):
		done(false)
		return
	var entry: Dictionary = map.structure_placement_at(anchor)
	var ok: bool = (
		entry.get("name") == "castle"
		and entry.get("owner") == 1
		and entry.get("rotation", 0) == 0
		and BuildCosts.balance(inventory) == funds - PRICE
	)
	if not ok:
		printerr("build_castle: placement or 95/70 debit failed at ", anchor)
		done(false)
		return
	await snapshot("extra-castle-placed")
	done(true)


func _place(
	map: TileMap, interaction: Interaction, anchor: Vector2i, reasons: Array[String], label: String
) -> bool:
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.CASTLE)
	var center := root.get_visible_rect().get_center()
	var origin := interaction.build.cost_cell
	var start := root.get_final_transform() * (center + Vector2(0, 64))
	var delta := to_window(map, map.map_to_local(anchor)) - to_window(map, map.map_to_local(origin))
	var checked := [false]
	await BuildDrag.drag_touch(
		self,
		start,
		start + delta,
		func() -> void:
			var build := interaction.build
			var strip := current_scene.get_node("CanvasLayer1/BuildTargetStrip") as Control
			checked[0] = (
				build.cost_cell == anchor
				and build.reasons == reasons
				and build.price == PRICE
				and build.cell_ok.all(func(valid: bool) -> bool: return valid == reasons.is_empty())
				and strip.is_visible_in_tree()
			)
			if checked[0]:
				await snapshot(label)
			else:
				printerr(
					"build_castle: preview at ",
					build.cost_cell,
					" price ",
					build.price,
					" reasons ",
					build.reasons
				)
	)
	return checked[0]


func _find_site(map: TileMap) -> Dictionary:
	var feet := hero().get_node("CollisionShape2D") as CollisionShape2D
	var from := map.local_to_map(map.to_local(feet.global_position))
	var placer := ConstructionPlacer.new(map)
	for radius in range(1, 48):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var anchor := from + Vector2i(x, y)
				if not placer.can_place_geometry(BuildCosts.CASTLE, [anchor]).is_empty():
					continue
				for offset in [Vector2i(0, 3), Vector2i(-2, 3), Vector2i(2, 3)]:
					var stand: Vector2i = anchor + offset
					var route := WalkCells.route(map, from, stand, 1)
					if not route.is_empty():
						return {"anchor": anchor, "route": route.slice(1)}
	return {}
