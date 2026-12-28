extends RefCounted
## A wide island with an unobstructed walk between home and a seeded ruin.

const SITE_RADIUS_SQUARED := 24 * 24
const OCCUPIED_SEED := 99
const HOME := Vector2i(0, -1)
const GATE := Vector2i(-106, 39)
const OUTSIDE := GATE + Vector2i.DOWN


static func params(seed_value := 43) -> MapGenParams:
	var result := MapGenParams.make_defaults()
	result.altitude_seed = seed_value
	result.moisture_seed = seed_value + 1
	result.temperature_seed = seed_value + 2
	result.items_seed = seed_value + 3
	result.biome_seed = seed_value + 4
	result.island_radius = 480
	result.altitude_frequency = 0.001
	result.moisture_frequency = 0.001
	result.biome_frequency = 0.0
	result.tree_min_chance = 0.65
	result.bush_min_chance = 0.20
	return result


static func nearest_citadel(map: TileMap) -> Dictionary:
	var home := StartCastle.home_anchor(map, 1)
	var gate := Vector2i.MAX
	var distance := INF
	var walls: Array = map.free_wall_cells(true)
	for row: Array in walls:
		var cell: Vector2i = row[0]
		var from_home := home.distance_squared_to(cell)
		if row[1] == 0 and row[2] and row[4] and from_home < distance:
			gate = cell
			distance = from_home
	if gate == Vector2i.MAX:
		return {}
	var castle := Vector2i.MAX
	var towers: Array[Vector2i] = []
	for placement: Dictionary in map.placed_structures().values():
		var cell: Vector2i = placement.anchor
		if placement.owner == 0 and cell.distance_squared_to(gate) < SITE_RADIUS_SQUARED:
			if placement.name == "castle":
				castle = cell
			elif placement.name == "tower_wood":
				towers.append(cell)
	if castle == Vector2i.MAX or towers.size() != 2:
		return {}
	var ring: Array[Vector2i] = []
	for row: Array in walls:
		var cell: Vector2i = row[0]
		if row[1] == 0 and cell.distance_squared_to(castle) < SITE_RADIUS_SQUARED:
			ring.append(cell)
	return {"gate": gate, "castle": castle, "towers": towers, "walls": ring}


static func nearest_foundation(map: TileMap) -> Dictionary:
	var home := StartCastle.home_anchor(map, 1)
	var nearest := {}
	var distance := INF
	for placement: Dictionary in map.placed_structures().values():
		var anchor: Vector2i = placement.anchor
		if placement.name == "castle_foundation" and home.distance_squared_to(anchor) < distance:
			nearest = placement
			distance = home.distance_squared_to(anchor)
	return nearest if nearest.is_empty() else map.structure_placement_at(nearest.anchor)


static func living_defenders(soldiers: SoldierRequests, castle: Vector2i) -> Array[Soldier]:
	var out: Array[Soldier] = []
	for soldier: Soldier in soldiers.soldiers():
		if (
			soldier.ruin_site == WorldSave.cell_key(castle)
			and soldier.owner_peer == StructurePlacer.OWNER_MOBS
			and soldier.state != Mob.State.DYING
		):
			out.append(soldier)
	return out
