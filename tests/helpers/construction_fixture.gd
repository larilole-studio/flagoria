extends RefCounted
## A natural four-cell channel and an adjacent wall lane on the seed-11 world.

const SHORE := Vector2i(42, -17)
const FAR_SHORE := Vector2i(47, -17)
const WEST_RUN: Array[Vector2i] = [Vector2i(43, -17), Vector2i(44, -17)]
const EAST_RUN: Array[Vector2i] = [Vector2i(45, -17), Vector2i(46, -17)]
const BRANCH := Vector2i(44, -16)
const TOWER := Vector2i(44, -18)
const GATE := Vector2i(47, -19)
const SOUTH := Vector2i(47, -18)
const NORTH := Vector2i(47, -20)
const BREAK_WALL := Vector2i(48, -19)
const WALLS: Array[Vector2i] = [Vector2i(46, -19), GATE, BREAK_WALL]

const STRAIGHT := ["H_START", "H", "H", "H_END", "water"]
const JOIN_PENDING := ["H_START", "H_TIP_E", "water", "water", "water"]
const JUNCTION := ["H_START", "T_N", "H", "H_END", "V_TIP_S"]


static func bridge_tiles(map: TileMap) -> Array:
	var tiles := []
	for cell: Vector2i in WEST_RUN + EAST_RUN + [BRANCH]:
		if not map.has_bridge(cell):
			tiles.append("water" if map.is_open_sea(cell) else "occupied")
			continue
		var atlas := map.get_cell_atlas_coords(0, cell)
		var name := ""
		for key: String in TileCatalog.TILES:
			if key.begins_with("BRIDGE_PLANK_") and TileCatalog.TILES[key]["atlas"] == atlas:
				name = key.trim_prefix("BRIDGE_PLANK_").trim_suffix("_WATER")
				break
		tiles.append(name if map.is_walkable_land(cell) else "blocked")
	return tiles


static func wall_tiles(map: TileMap) -> Array:
	var tiles := []
	for cell: Vector2i in WALLS:
		var state: Dictionary = map.wall_state(cell)
		var atlas := map.get_cell_atlas_coords(1, cell) if map.has_wall(cell) else Vector2i(-1, -1)
		tiles.append(
			[state.get("owner", 0), state.get("gate", false), map.wall_hp(cell), [atlas.x, atlas.y]]
		)
	return tiles
