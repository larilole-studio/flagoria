extends RefCounted
## Shared reach geometry and local selection for the barracks gate chip.

const OPEN := 20.0
const CLOSE := 32.0

const NEIGHBOR_CLOCK := [
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(-1, -1),
	Vector2i(1, -1)
]

var pinned_id := 0
var _rotations: Array[Structure] = []


func _init() -> void:
	var barracks := StructurePlacer.load_named("barracks")
	if barracks != null:
		for turns in 4:
			_rotations.append(Structure.rotated(barracks, turns))


static func owned(entry: Dictionary, peer: int) -> bool:
	return entry.get("name") == "barracks" and entry.get("owner") == peer


func current(map: TileMap, peer: int) -> Dictionary:
	var entry: Dictionary = map.placed_structures().get(pinned_id, {})
	return entry if owned(entry, peer) else {}


func select(map: TileMap, peer: int, hero_pos: Vector2) -> Dictionary:
	var placements: Dictionary = map.placed_structures()
	var pinned: Dictionary = placements.get(pinned_id, {})
	if owned(pinned, peer) and distance(map, pinned, hero_pos) <= CLOSE:
		return pinned
	pinned_id = 0
	var nearest := INF
	for id: int in placements:
		var entry: Dictionary = placements[id]
		if not owned(entry, peer):
			continue
		var gap := distance(map, entry, hero_pos)
		if gap <= OPEN and gap < nearest:
			nearest = gap
			pinned_id = id
	return placements.get(pinned_id, {})


func distance(map: TileMap, entry: Dictionary, world_pos: Vector2) -> float:
	if _rotations.is_empty():
		return INF
	var structure := _rotations[posmod(int(entry.get("rotation", 0)), 4)]
	var anchor: Vector2i = entry["anchor"]
	var first := anchor - structure.anchor
	var half_tile := Vector2(map.tile_set.tile_size) / 2.0
	var low := map.map_to_local(first) - half_tile
	var high := map.map_to_local(first + structure.size - Vector2i.ONE) + half_tile
	var closest := map.to_local(world_pos).clamp(low, high)
	return world_pos.distance_to(map.to_global(closest))


static func spawn_cell(map: TileMap, anchor: Vector2i, rotation: int) -> Vector2:
	var base := StructurePlacer.load_named("barracks")
	if base == null:
		return Vector2.INF
	var structure := Structure.rotated(base, rotation)
	var footprint := StructurePlacer.footprint(structure, anchor)
	for off: Vector2i in NEIGHBOR_CLOCK:
		var cell: Vector2i = anchor + off
		if footprint.has(cell):
			continue
		if WorldCellQueries.on_land(map, cell) and map.predicted_clear(cell):
			return map.map_to_local(cell)
	return Vector2.INF
