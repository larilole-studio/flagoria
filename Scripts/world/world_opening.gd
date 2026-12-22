extends RefCounted
## Prepare opening placements before the host accepts peers or spawns NPCs.

const StarterSupply = preload("res://Scripts/world/starter_supply.gd")
const RuinedKingdomPlanner = preload("res://Scripts/world/ruined_kingdom_planner.gd")


static func prepare(
	map, params: MapGenParams, with_castle: bool, reserve_supplies: bool, fresh_world: bool
) -> void:
	# Capture the shared reservation before a home can move the spawn to its gate.
	var shared_origin: Vector2i = map.resolve_player_spawn() if fresh_world else Vector2i.ZERO
	if with_castle and not StructureSaves.adopt_start_castle(map, 1):
		map.place_start_castle(1)
	if reserve_supplies:
		StarterSupply.populate(map, params)
	if fresh_world:
		_place_ruins(map, params, shared_origin, with_castle)


static func _place_ruins(
	map, params: MapGenParams, shared_origin: Vector2i, with_castle: bool
) -> void:
	var opening_cells: Array[Vector2i] = []
	if with_castle:
		opening_cells.assign([map.resolve_player_spawn(), StartCastle.home_anchor(map, 1)])
	var plan := RuinedKingdomPlanner.plan(map, params, shared_origin, true, opening_cells, true)
	var castle := StructurePlacer.load_named("castle")
	for site: Dictionary in plan["sites"]:
		var shell: Dictionary = site["pieces"][0]
		map.place_structure(
			castle, shell["anchor"], StructurePlacer.OWNER_NEUTRAL, shell["rotation"]
		)
