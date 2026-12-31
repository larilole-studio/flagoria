extends RefCounted
## Prepare opening placements before the host accepts peers or spawns NPCs.

const OwnedState = preload("res://Scripts/net/owned_state.gd")
const IslandSpawnPlanner = preload("res://Scripts/world/island_spawn_planner.gd")
const StarterSupply = preload("res://Scripts/world/starter_supply.gd")
const RuinedKingdomPlanner = preload("res://Scripts/world/ruined_kingdom_planner.gd")
const RuinedSites = preload("res://Scripts/world/ruined_sites.gd")


static func prepare(
	map,
	params: MapGenParams,
	with_castle: bool,
	reserve_supplies: bool,
	fresh_world: bool,
	homes: Array[Vector2i]
) -> void:
	# Capture the shared reservation before a home can move the spawn to its gate.
	var shared_origin: Vector2i = map.resolve_player_spawn() if fresh_world else Vector2i.ZERO
	if reserve_supplies and params.starting_players > 1:
		var plan := IslandSpawnPlanner.new(map, params.altitude_seed).plan(
			clampi(params.starting_players, 2, MapGenParams.MAX_STARTING_PLAYERS)
		)
		for anchor in plan:
			var owner := OwnedState.FIRST_DORMANT_OWNER + homes.size()
			if homes.is_empty() and with_castle:
				owner = 1
			if StartCastle.place_planned(map, anchor, owner):
				homes.append(anchor)
	if not homes.is_empty():
		map.set_castle_spawn(homes[0] + StartCastle.GATE_FRONT)
	elif with_castle and not StructureSaves.adopt_start_castle(map, 1):
		map.place_start_castle(1)
	if reserve_supplies:
		StarterSupply.populate(map, params)
	if fresh_world:
		_place_ruins(map, params, shared_origin, with_castle, homes)


static func _place_ruins(
	map, params: MapGenParams, shared_origin: Vector2i, with_castle: bool, homes: Array[Vector2i]
) -> void:
	var opening_cells: Array[Vector2i] = homes.duplicate()
	if with_castle:
		opening_cells.assign([map.resolve_player_spawn(), StartCastle.home_anchor(map, 1)])
	var plan := RuinedKingdomPlanner.plan(
		map, params, shared_origin, true, opening_cells, false, true
	)
	var blueprints := {
		BuildCosts.CASTLE: StructurePlacer.load_named(BuildCosts.CASTLE),
		BuildCosts.CASTLE_FOUNDATION: StructurePlacer.load_named(BuildCosts.CASTLE_FOUNDATION),
		&"tower_wood": StructurePlacer.load_named("tower_wood"),
	}
	var foundation_next := params.altitude_seed % 2 == 0
	for site: Dictionary in plan["sites"]:
		if site.tier == "early":
			_apply_site(map, site, blueprints, foundation_next)
			foundation_next = not foundation_next
		elif _has_closed_courtyard(site):
			_apply_site(map, site, blueprints, false)


static func _apply_site(map, site: Dictionary, blueprints: Dictionary, foundation: bool) -> void:
	var placed: Array[int] = []
	var towers: Array[Vector2i] = []
	for piece: Dictionary in site.pieces:
		var name: StringName = (
			BuildCosts.CASTLE_FOUNDATION if foundation and piece.name == "castle" else piece.name
		)
		var id: int = map._structures.place_from_host(
			blueprints[name], piece.anchor, 0, piece.rotation, 0, false
		)
		if id <= 0:
			_rollback(map, placed)
			return
		placed.append(id)
		if piece.name == "tower_wood":
			towers.append(piece.anchor)
	var before: Array = map.free_wall_cells(true)
	var rows := before.duplicate()
	for cell: Vector2i in site.walls:
		rows.append([cell, 0, cell == site.gate, WallBuilder.STONE_HP, true])
	map.replace_wall_cells_from_host(rows)
	var registry = RuinedSites.for_map(map)
	var occupied: bool = site.occupied
	if not registry.register(site.tier, site.castle_flag, towers, site.walls, site.gate, occupied):
		map.replace_wall_cells_from_host(before)
		_rollback(map, placed)
		return
	if occupied:
		var soldiers := map.get_node_or_null("../Soldiers") as SoldierRequests
		if soldiers != null:
			var site_id := WorldSave.cell_key(site.castle_flag)
			var facing: Vector2i = (site.approach - site.gate) / 2
			var across := Vector2i(facing.y, -facing.x)
			for cell: Vector2i in [site.gate - facing, site.castle_flag + facing + across]:
				var post := WorldCellQueries.standing_position(map, cell)
				(
					soldiers
					. spawn_saved(
						{
							"name": "ruin_guard_%d_%d" % [cell.x, cell.y],
							"owner": StructurePlacer.OWNER_MOBS,
							"pos": post,
							"move_target": post,
							"order": "guard",
							"seed": hash(cell),
							"ruin_site": site_id,
						}
					)
				)
	if site.walls.is_empty():
		map._walls.resolve()
	map.ground_changed.emit(site.plot)


static func _rollback(map, placements: Array[int]) -> void:
	for id: int in placements:
		map._structures.remove(id, false)
	map._walls.resolve()


static func _has_closed_courtyard(site: Dictionary) -> bool:
	# Cities flood from tower flags and treat the gate as part of the enclosure.
	var barriers := {}
	for cell: Vector2i in site.walls:
		barriers[cell] = true
	var seen := {}
	var todo: Array[Vector2i] = [site.pieces[1].anchor + Vector2i.UP]
	while not todo.is_empty():
		var cell: Vector2i = todo.pop_back()
		if seen.has(cell) or barriers.has(cell):
			continue
		if not site.plot.has_point(cell):
			return false
		seen[cell] = true
		for step: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			todo.append(cell + step)
	return not seen.is_empty()
