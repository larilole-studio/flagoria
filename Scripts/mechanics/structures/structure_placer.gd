class_name StructurePlacer
extends RefCounted
## Owns placed footprints and rebuilds them from join snapshots before chunks draw.

signal health_display_changed
signal flags_removed

const StructureArt := preload("res://Scripts/mechanics/structures/structure_art.gd")
const RuinedSites := preload("res://Scripts/world/ruined_sites.gd")
const _WorldMap := preload("res://Scripts/world/TileMap.gd")
const _FootprintOrientation := preload("res://Scripts/mechanics/building/footprint_orientation.gd")

const WATER := "water"
const TREE := "tree"
const BUSH := "bush"
const OUT_OF_MAP := "out of map"
const OVERLAPS_STRUCTURE := "overlaps another structure"
const OVERLAPS_PLAYER := "overlaps a player"
const OVERLAPS_MOB := "overlaps a mob"
const MULTIPLAYER_ON := "multiplayer on"
const OWNER_NEUTRAL := 0
const OWNER_MOBS := -1
const OWNER_FLAGS := {
	1: "PROP_FLAG_BLUE", OWNER_NEUTRAL: "PROP_FLAG_NEUTRAL", OWNER_MOBS: "PROP_FLAG_MOBS"
}
const OTHER_OWNER_FLAG := "PROP_FLAG_RED"
const DIR := "res://structures"
# Invisible atlas alternatives preserve the structures' original collision shapes.
const INVISIBLE_COLLISION_TILE := 1

## Placed cell -> [ground atlas, object atlas, placement id, hero exit].
var _cells: Dictionary = {}
## Auto wall or tower-ring cell -> WallSolver entry.
var _auto: Dictionary = {}
## Placement id -> name, owner, anchor and optional rotation, start_castle and hp.
var _placed: Dictionary = {}
var _footprints: Dictionary = {}  ## Placement id -> occupied cells.
var _flags: Dictionary = {}  ## Placement id -> capture cells.
var _next_id := 1
var _map: _WorldMap
## Placement id -> facing sprite at the anchor (#493).
var _markers: Dictionary = {}
var _production_sprites: Dictionary[int, AnimatedSprite2D] = {}
var _art: StructureArt


func _init(map: _WorldMap) -> void:
	_map = map
	_art = StructureArt.new(map)


func has_cell(cell: Vector2i) -> bool:
	return _cells.has(cell)


func ground_at(cell: Vector2i, default: Vector2i) -> Vector2i:
	## The placed ground at `cell`, or `default` where the structure keeps it.
	var g: Vector2i = _cells[cell][0] if _cells.has(cell) else _WorldMap.NO_PLANT
	return default if g == _WorldMap.NO_PLANT else g


func object_at(cell: Vector2i) -> Vector2i:
	## The placed object at `cell` (has_cell must be true), or NO_PLANT.
	return _cells[cell][1]


func paint_object(cell: Vector2i) -> void:
	var atlas := object_at(cell)
	if atlas != _WorldMap.NO_PLANT:
		var id := placement_at(cell)
		var kind: String = _placed[id]["name"]
		var elevated := _art.has_sprite(id) and DefenseStats.TYPES.has(kind)
		var hidden := kind == "castle" or _production_sprites.has(id) or elevated
		var alternative := INVISIBLE_COLLISION_TILE if hidden else 0
		var painted_atlas := TileCatalog.CASTLE_KEEP_SOLID if kind == "castle" else atlas
		_map.set_cell(1, cell, TileCatalog.SOURCE_ID, painted_atlas, alternative)
	GroundShadows.refresh_at(_map, cell)


func restore_objects(changed_cells: Array[Vector2i]) -> void:
	## Placed sprites own their collision tiles. Direct edits are repainted
	## after the layer update, once the structure API has finished its writes.
	for cell in changed_cells:
		var id := placement_at(cell)
		if _art.has_sprite(id) or _production_sprites.has(id):
			paint_object(cell)


func front_y_at(cell: Vector2i, kind: StringName) -> float:
	var id := placement_at(cell)
	if id == 0 or _placed[id]["name"] != kind:
		return INF
	match kind:
		DefenseStats.WOOD:
			return _art.tower_front_y(id)
		&"castle":
			if _art.has_sprite(id) and object_at(cell) != _WorldMap.NO_PLANT:
				return _map.map_to_local(cell).y + _map.tile_set.tile_size.y / 2.0
	return INF


func placements() -> Dictionary:
	return _placed.duplicate(true)


func is_hero_exit(cell: Vector2i, peer_id: int) -> bool:
	return _cells.has(cell) and _cells[cell][3] and _placed[_cells[cell][2]]["owner"] == peer_id


func placement_at(cell: Vector2i) -> int:
	return _cells[cell][2] if _cells.has(cell) else 0


func placement_details_at(cell: Vector2i) -> Dictionary:
	return placement_details(placement_at(cell))


func placement_details(id: int) -> Dictionary:
	if not _placed.has(id):
		return {}
	var details: Dictionary = _placed[id].duplicate()
	details["id"] = id
	details["cells"] = _footprints[id].duplicate()
	return details


func set_building_hp(id: int, remaining: int) -> void:
	if _placed.has(id):
		_placed[id]["hp"] = remaining
		health_display_changed.emit()


func mark_start_castle(id: int, home_owner := 0) -> void:
	if _placed.has(id):
		_placed[id]["start_castle"] = true
		_placed[id]["home_owner"] = home_owner if home_owner > 0 else _placed[id]["owner"]


func remove(id: int, publish := true) -> bool:
	if not _placed.has(id) or _placed[id].get("start_castle", false):
		return false
	var cells: Array[Vector2i] = _footprints[id]
	RuinedSites.for_map(_map).forget_placement(id)
	_placed.erase(id)
	_art.erase(id)
	if _production_sprites.has(id):
		_map.remove_child(_production_sprites[id])
		_production_sprites[id].queue_free()
		_production_sprites.erase(id)
	_map.mine_production.remove_mine(id)
	_map.sawmill_production.remove_sawmill(id)
	_footprints.erase(id)
	if _flags.erase(id) and publish:
		flags_removed.emit()
	var marker := _markers.get(id) as Sprite2D
	if is_instance_valid(marker):
		marker.hide()
		marker.queue_free()
	_markers.erase(id)
	var bounds := Rect2i(cells[0], Vector2i.ONE)
	for cell in cells:
		_cells.erase(cell)
		_auto.erase(cell)
		_map.tree_sprouts().untouch(cell)
		if _map.is_drawn(cell):
			_map.erase_cell(1, cell)
			_map.erase_cell(_WorldMap.GROUND_DECOR_LAYER, cell)
			_map.repaint_ground_cell(cell)
		_map.invalidate_painted_cell(cell)
		bounds = bounds.expand(cell)
	if publish:
		_map._walls.resolve()
		_map.ground_changed.emit(bounds)
	return true


func clear() -> void:
	_art.clear()
	_FootprintOrientation.clear_sprites(_markers)
	for sprite in _production_sprites.values():
		_map.remove_child(sprite)
		sprite.queue_free()
	_production_sprites.clear()
	var old_cells := _cells
	_cells = {}
	_auto.clear()
	for cell: Vector2i in old_cells:
		if _map.is_drawn(cell):
			_map.erase_cell(1, cell)
			_map.erase_cell(_WorldMap.GROUND_DECOR_LAYER, cell)
			_map.repaint_ground_cell(cell)
		_map.invalidate_painted_cell(cell)
	_placed.clear()
	_map.mine_production.clear()
	_map.sawmill_production.clear()
	_footprints.clear()
	_flags.clear()
	flags_removed.emit()
	_next_id = 1
	health_display_changed.emit()


func set_upgrade_level(id: int, level: int, hp: int, garrison_tiers := 0) -> bool:
	var kind: String = _placed.get(id, {}).get("name", "")
	if not BuildingLevels.valid_upgrade(kind, level):
		return false
	if DefenseStats.TYPES.has(kind):
		_art.set_tower_level(id, level, _placed[id].get("upgrade_level", 0))
	elif BuildingLevels.has_forge(kind):
		_art.set_forge_building_level(id, level)
	else:
		_art.set_production_level(
			id, kind, _production_sprites[id], level, _placed[id].get("upgrade_level", 0)
		)
	_placed[id]["upgrade_level"] = level
	if kind == BuildCosts.CASTLE:
		_placed[id]["garrison_tiers"] = garrison_tiers & 3
	set_building_hp(id, hp)
	return true


func auto_cells() -> Dictionary:
	return _auto.duplicate()


func sync_wall_art(walls: Dictionary) -> void:
	_art.sync_wall_joins(walls)


func apply_solved(cell: Vector2i, tile_name: String) -> void:
	var atlas: Vector2i = _atlas(tile_name)
	if not _cells.has(cell) or _cells[cell][1] == atlas:
		return
	_cells[cell][1] = atlas
	_map._predict_cache.erase(cell)
	if not _map.is_drawn(cell):
		return
	_map.erase_cell(1, cell)
	_map.erase_cell(_WorldMap.GROUND_DECOR_LAYER, cell)
	paint_object(cell)


func can_place(
	structure: Structure,
	anchor_cell: Vector2i,
	quarter_turns: int = 0,
	from_host := false,
	actors := true,
	replacing := 0
) -> Array[String]:
	## Why `structure` cannot go with its anchor on `anchor_cell`; empty when
	## it can. Each reason appears once, in the order of the constants above.
	## Read from predict_cell, so it works on cells not drawn yet. `quarter_turns`
	## is clockwise (#493). `from_host` skips the multiplayer refuse: the host
	## already decided (#497, #278). `actors` false skips players and mobs, so
	## a search can reject terrain before it measures bodies.
	var found := {}
	if not from_host and Interaction.multiplayer_on(_map.multiplayer):
		found[MULTIPLAYER_ON] = true
	var mobs := {}
	var players: Array[Rect2] = []
	if actors:
		mobs = _map.mob_cells()
		players = WorldCellQueries.player_rects(_map)
	var placed := Structure.rotated(structure, quarter_turns)
	for cell: Vector2i in footprint(placed, anchor_cell):
		var p: Array = _map.predict_cell(cell)
		if not WorldCellQueries.on_land(_map, cell):
			found[WATER] = true
		elif (
			p[1] == TileCatalog.TREE
			or p[1] == TileCatalog.TREE_BUSHY
			or p[1] == TileCatalog.PINE
			or p[1] == TileCatalog.TREE_BIRCH_BOTTOM
			or p[1] == TileCatalog.TREE_BIRCH_TOP
		):
			found[TREE] = true
		elif p[1] == TileCatalog.BUSH:
			found[BUSH] = true
		if _outside_world(cell):
			found[OUT_OF_MAP] = true
		var occupant := placement_at(cell)
		if (occupant != 0 and occupant != replacing) or _map.has_wall(cell):
			found[OVERLAPS_STRUCTURE] = true
		if actors and WorldCellQueries.overlaps_player(_map, players, cell):
			found[OVERLAPS_PLAYER] = true
		if actors and mobs.has(cell):
			found[OVERLAPS_MOB] = true
	var out: Array[String] = []
	for reason in [
		WATER,
		TREE,
		BUSH,
		OUT_OF_MAP,
		OVERLAPS_STRUCTURE,
		OVERLAPS_PLAYER,
		OVERLAPS_MOB,
		MULTIPLAYER_ON
	]:
		if found.has(reason):
			out.append(reason)
	return out


func place(structure: Structure, anchor_cell: Vector2i, owner: int, quarter_turns: int = 0) -> int:
	## Returns the placement ID, or -1 if its footprint is refused.
	if not can_place(structure, anchor_cell, quarter_turns).is_empty():
		return -1
	return _write(structure, anchor_cell, owner, quarter_turns)


func place_from_host(
	structure: Structure,
	anchor_cell: Vector2i,
	owner: int,
	quarter_turns: int = 0,
	placement_id: int = 0,
	publish := true
) -> int:
	## Apply a host-approved footprint without the local multiplayer gate.
	if not can_place(structure, anchor_cell, quarter_turns, true).is_empty():
		return -1
	return _write(structure, anchor_cell, owner, quarter_turns, placement_id, publish)


func finish_foundation(id: int, owner: int, castle: Structure) -> bool:
	## Replace geometry and metadata under the same saved and replicated identity.
	var entry: Dictionary = _placed.get(id, {})
	if (
		castle == null
		or entry.get("name") != BuildCosts.CASTLE_FOUNDATION
		or entry.get("owner") != owner
		or not remove(id, false)
	):
		return false
	_write(castle, entry.anchor, owner, entry.get("rotation", 0), id)
	return true


func to_sync(include_identity := false, ids := []) -> Array:
	return StructureSaves.sync_rows(_placed, include_identity, ids)


func replace_from_host(list: Array, wall_rows: Variant = null) -> int:
	clear()
	return restore_rows(list, wall_rows)


func restore_rows(list: Array, wall_rows: Variant = null, solve_walls := true) -> int:
	var changed := StructureSaves.apply_sync_rows(self, list)
	if solve_walls:
		if wall_rows == null:
			_map._walls.resolve()
		else:
			_map._walls.replace_from_host(wall_rows, true)
	for bounds in changed:
		_map.ground_changed.emit(bounds)
	return _placed.size()


static func load_named(structure_name: String) -> Structure:
	## The shipped structure file `structure_name` (res://structures/NAME.txt),
	## or null when the name is not one.
	var path := "%s/%s.txt" % [DIR, structure_name]
	if (
		RegEx.create_from_string("^[a-z0-9_]+$").search(structure_name) == null
		or not FileAccess.file_exists(path)
	):
		return null
	return Structure.parse(FileAccess.get_file_as_string(path))["structure"]


func _write(
	structure: Structure,
	anchor_cell: Vector2i,
	owner: int,
	quarter_turns: int,
	placement_id: int = 0,
	publish := true
) -> int:
	var id := placement_id if placement_id > 0 else _next_id
	_next_id = maxi(_next_id, id + 1)
	var placed := Structure.rotated(structure, quarter_turns)
	var foot := footprint(placed, anchor_cell)
	var is_mine := structure.name == MineProduction.STRUCTURE_NAME
	var is_sawmill := structure.name == SawmillProduction.STRUCTURE_NAME
	var is_tower := DefenseStats.TYPES.has(structure.name)
	var occupied: Array[Vector2i] = []
	var flags: Array[Vector2i] = []
	for cell: Vector2i in foot:
		var g: Dictionary = foot[cell][0]
		var o: Dictionary = foot[cell][1]
		var ground := _WorldMap.NO_PLANT if g.is_empty() else _atlas(g["tile"])
		var object := _WorldMap.NO_PLANT
		if not o.is_empty():
			var tile: String = o["tile"]
			var attrs: PackedStringArray = o["attributes"]
			if "team" in attrs and tile.begins_with("PROP_FLAG_"):
				flags.append(cell)
				tile = OWNER_FLAGS.get(owner, OTHER_OWNER_FLAG)
			elif "team" in attrs and tile == "WALL_GATE_H":
				flags.append(cell)
			if "auto" not in attrs or not _remember_auto(placed, anchor_cell, cell, tile, attrs):
				object = _atlas(tile)
		_cells[cell] = [ground, object, id, "hero_exit" in o.get("attributes", [])]
		occupied.append(cell)
		_map.forget_cut(cell)
		_map._predict_cache.erase(cell)
		if not _map.is_drawn(cell):
			continue  # not drawn yet: generate_chunk draws it
		if ground != _WorldMap.NO_PLANT:
			_map.claim_ground(cell, ground)
		_map.erase_cell(1, cell)
		_map.erase_cell(_WorldMap.GROUND_DECOR_LAYER, cell)
		if object != _WorldMap.NO_PLANT:
			var alternative := INVISIBLE_COLLISION_TILE if is_mine or is_sawmill or is_tower else 0
			_map.set_cell(1, cell, TileCatalog.SOURCE_ID, object, alternative)
	_footprints[id] = occupied
	var meta := {"name": structure.name, "owner": owner, "anchor": anchor_cell}
	var turns := posmod(quarter_turns, 4)
	if turns != 0:
		meta["rotation"] = turns
	_placed[id] = meta
	_art.attach(id, structure.name, anchor_cell - placed.anchor, owner, turns)
	if is_mine:
		_map.mine_production.register_mine(id)
		_production_sprites[id] = MineCart.attach(
			_map, _map.mine_production, id, anchor_cell - placed.anchor, turns
		)
	elif is_sawmill:
		_map.sawmill_production.register_sawmill(id)
		_production_sprites[id] = SawmillAnim.attach(_map, id, anchor_cell - placed.anchor, turns)
	if is_mine or is_sawmill:
		_art.attach_production(id, structure.name, owner, _production_sprites[id])
	if not flags.is_empty():
		_flags[id] = flags
	if not is_mine and not is_sawmill:
		_FootprintOrientation.sync_sprite(_map, _markers, id, anchor_cell, turns)
	if publish:
		_map._walls.resolve()
		_map.ground_changed.emit(Rect2i(anchor_cell - placed.anchor, placed.size))
	return id


func _remember_auto(
	structure: Structure,
	anchor_cell: Vector2i,
	cell: Vector2i,
	tile: String,
	attrs: PackedStringArray
) -> bool:
	## Record a solved wall or tower ring. False when `tile` is neither.
	if tile.begins_with("TOWER_"):
		var ring := WallSolver.ring_at(cell - anchor_cell + structure.anchor)
		if ring == "":
			return false
		_auto[cell] = {"family": WallSolver.TOWER, "ring": ring}
		return true
	if tile.begins_with("WALL_"):
		_auto[cell] = {
			"family": WallSolver.STONE,
			"hide_collar": structure.name == "castle",
			"gate": tile.contains("GATE"),
			"open": "open" in attrs,
		}
		return true
	return false


func towers() -> Dictionary:
	return _flags.duplicate(true)


func owner_of(id: int) -> int:
	return _placed[id]["owner"] if _placed.has(id) else 0


func set_owner(id: int, owner: int, publish := true) -> void:
	## Hand placement `id` to `owner` (a captured tower, #274).
	if not _placed.has(id):
		return
	_placed[id]["owner"] = owner
	_art.update_owner(id, owner, _placed[id]["name"], _production_sprites.get(id))
	var flag := _atlas(OWNER_FLAGS.get(owner, OTHER_OWNER_FLAG))
	for cell: Vector2i in _flags.get(id, []):
		if _auto.has(cell):
			continue  # A capture point on a solved gate does not replace its wall tile.
		_cells[cell][1] = flag
		_map._predict_cache.erase(cell)
		if _map.get_cell_source_id(1, cell) != -1:
			paint_object(cell)
	if publish and _placed[id].has("hp"):
		health_display_changed.emit()


static func footprint(structure: Structure, anchor_cell: Vector2i) -> Dictionary:
	var reserve_all := [
		MineProduction.STRUCTURE_NAME,
		BuildCosts.SAWMILL,
		BuildCosts.BARRACKS,
		BuildCosts.CASTLE_FOUNDATION
	]
	return structure.footprint_at(anchor_cell, structure.name in reserve_all)


func _outside_world(cell: Vector2i) -> bool:
	var e := _map.archipelago_world_extent
	return _map.archipelago_spacing > 0 and e > 0 and (absi(cell.x) > e or absi(cell.y) > e)


static func _atlas(tile: String) -> Vector2i:
	return TileCatalog.TILES[tile]["atlas"]
