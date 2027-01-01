class_name WallBuilder
extends RefCounted
## Free-form palisades solved with structure walls and tower rings (#276, #414).
## Pieces on layer 1. Each stone side draws its own CAP_COLLAR_* on the next
## cap layer, in N, E, S, W order. Caps add no collision.

const _WorldMap := preload("res://Scripts/world/TileMap.gd")
const RuinedSites := preload("res://Scripts/world/ruined_sites.gd")

const CAP_LAYER := 3
const CAP_LAYER_2 := 4
const CAP_LAYER_3 := 5
const CAP_LAYER_4 := 6
const CAP_LAYERS: Array[int] = [3, 4, 5, 6]
## Alternatives 2–5 lower a rear collar to wall height on cap layers 3–6.
const FIRST_REAR_CAP_ALT := 2
const MAX_HP := WallProgression.BASE_HP
const STONE_HP := 28
const ABUTMENT_RINGS := ["barracks"]
const ABUTMENT_STONE := Color("#8e97a3")
const ABUTMENT_LIGHT := Color("#c9cfd6")
const ABUTMENT_MORTAR := Color("#5b6270")
const NO_WALL := Vector2i(1 << 20, 0)

## Free-form wall cells -> WallSolver entry (family, owner and gate).
var _wall_cells: Dictionary = {}
## Free-form cell -> remaining hit points (#35).
var _hp: Dictionary = {}
## Solved TileCatalog atlas at each free-form cell (for redraw).
var _pieces: Dictionary = {}
## Free-form cell -> full CAP_COLLAR_* list (N, E, S, W order).
var _caps: Dictionary = {}
## Palisade cell -> collar names that belong behind a tower roof.
var _rear_caps: Dictionary = {}
var _map: _WorldMap
var _abutments: Dictionary[Vector2i, int] = {}
var _abutment_trim: Dictionary[Vector2i, Vector2i] = {}
var _abutment_art: Node2D
var _diagonal_joins: Array[Array] = []
var _diagonal_art: Node2D


func _init(map: _WorldMap) -> void:
	_map = map


func has_wall(cell: Vector2i) -> bool:
	return _wall_cells.has(cell)


func free_cells() -> Array:
	return _wall_cells.keys()


func hp(cell: Vector2i) -> int:
	## Remaining hits on a free-form wall, or -1 when `cell` is not one.
	if not _wall_cells.has(cell):
		return -1
	return int(_hp.get(cell, WallProgression.max_hp(_wall_cells[cell]["level"])))


func upgrade(cell: Vector2i) -> bool:
	return upgrade_run(_map, [cell])


static func upgrade_run(map: TileMap, cells: Array[Vector2i]) -> bool:
	var walls: WallBuilder = map._walls
	match WallProgression.upgrade_run(walls._wall_cells, walls._hp, cells):
		WallProgression.RunChange.INVALID:
			return false
		WallProgression.RunChange.RESOLVE:
			walls.resolve()
		_:
			for cell in cells:
				walls._paint_free(cell)
	return true


func piece(cell: Vector2i) -> Vector2i:
	## Atlas at `cell` (has_wall must be true).
	return _pieces[cell]


func piece_or(cell: Vector2i, default: Vector2i) -> Vector2i:
	return _pieces.get(cell, default)


func cap_names(cell: Vector2i) -> Array:
	## Collar names on this free-form cell, or empty.
	return (_caps.get(cell, []) as Array).duplicate()


func clear() -> void:
	RuinedSites.for_map(_map).clear()
	_wall_cells.clear()
	_pieces.clear()
	_caps.clear()
	_rear_caps.clear()
	_hp.clear()
	WallImpact.clear(_map)
	_abutment_trim.clear()
	var empty: Dictionary[Vector2i, int] = {}
	_refresh_abutment_art(empty)
	_refresh_diagonal_joins({})


func erase_cells(cells: Array[Vector2i]) -> bool:
	## Remove the selected free walls and re-solve when a wall changed.
	var removed := false
	for cell in cells:
		if not _wall_cells.has(cell):
			continue
		_erase_free(cell)
		removed = true
	if removed:
		resolve()
	return removed


func place_cells(cells: Array[Vector2i], owner := 0) -> bool:
	## Place the palisade run only when every cell is free and on land.
	if cells.is_empty():
		return false
	for cell in cells:
		if _wall_cells.has(cell) or not WorldCellQueries.on_land(_map, cell):
			return false
	for cell in cells:
		_wall_cells[cell] = _entry(owner, false)
		_hp[cell] = MAX_HP
	resolve()
	return true


func damage(cell: Vector2i, amount := 1) -> int:
	## One sword hit on a free-form palisade (#35). Returns the remainder, or
	## -1 when `cell` is not a free-form wall. Does not erase; the host erases at 0.
	if not has_wall(cell) or amount <= 0:
		return -1
	var left := maxi(0, hp(cell) - amount)
	_hp[cell] = left
	_paint_free(cell)
	return left


func nearest_in_arc(origin: Vector2, direction: float, reach: float, arc: float) -> Vector2i:
	## Nearest free-form wall in the sword arc (#35), same walk as
	## ObjectRemovals.cells_in_arc. Returns NO_WALL when none qualify.
	var best := NO_WALL
	var best_dist := INF
	var half := arc * 0.5
	var cell_px: float = float(_map.tile_set.tile_size.x) * _map.global_scale.x
	var radius := int(ceil(reach / cell_px)) + 1
	var centre := _map.local_to_map(_map.to_local(origin))
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var cell := centre + Vector2i(dx, dy)
			if not _wall_cells.has(cell):
				continue
			var offset := _map.to_global(_map.map_to_local(cell)) - origin
			if offset.length() > reach or offset.length() <= 0.001:
				continue
			if absf(angle_difference(direction, offset.angle())) > half:
				continue
			if offset.length() < best_dist:
				best_dist = offset.length()
				best = cell
	return best


func state(cell: Vector2i) -> Dictionary:
	return (_wall_cells.get(cell, {}) as Dictionary).duplicate()


func allows_passage(cell: Vector2i, peer_id: int, allow_ruin := false) -> bool:
	var entry: Dictionary = _wall_cells.get(cell, {})
	return (
		peer_id > 0
		and entry.get("gate", false)
		and (
			entry["owner"] == peer_id
			or (
				allow_ruin
				and entry["owner"] == 0
				and RuinedSites.for_map(_map).allows_neutral_gate(cell)
			)
		)
	)


func set_neutral_owners(cells: Array, owner: int) -> void:
	for cell: Vector2i in cells:
		_wall_cells[cell]["owner"] = owner


func toggle_gate(cell: Vector2i, owner: int) -> bool:
	if owner <= 0 or not _wall_cells.has(cell) or _wall_cells[cell]["owner"] != owner:
		return false
	_wall_cells[cell]["gate"] = not _wall_cells[cell]["gate"]
	resolve()
	return true


static func rebind_world_owner(map: TileMap, from: int, to: int) -> bool:
	var api := map.multiplayer
	if not api.is_server() and api.get_remote_sender_id() != 1:
		return false
	var changed := false
	var placements: Dictionary = map.placed_structures()
	for id: int in placements:
		var placement: Dictionary = placements[id]
		var home: bool = placement.get("home_owner", 0) == from
		if placement["owner"] == from or (home and placement["owner"] == 0):
			map._structures.set_owner(id, to)
			changed = true
		if home:
			map._structures.mark_start_castle(id, to)
			changed = true
	return map._walls._rebind_owner(from, to) or changed


func _rebind_owner(from: int, to: int) -> bool:
	var changed := false
	for entry: Dictionary in _wall_cells.values():
		if entry["owner"] == from:
			entry["owner"] = to
			changed = true
	return changed


func snapshot() -> Array:
	var rows: Array = []
	for cell: Vector2i in _wall_cells:
		var entry: Dictionary = _wall_cells[cell]
		rows.append([cell, entry["owner"], entry["gate"], hp(cell), entry["level"]])
	return rows


func replace_from_host(rows: Array) -> void:
	## Reconcile host topology and HP together. Plain cells are legacy walls.
	var keep := {}
	for row in rows:
		if row is Vector2i:
			keep[row] = [row, 0, false, hp(row) if has_wall(row) else MAX_HP]
		elif row is Array and row.size() in [4, 5] and row[0] is Vector2i:
			keep[row[0]] = row
	var changed := false
	for cell: Vector2i in _wall_cells.keys():
		if not keep.has(cell):
			_erase_free(cell)
			changed = true
	var repaints: Array[Vector2i] = []
	for cell: Vector2i in keep:
		var row: Array = keep[cell]
		var level := WallProgression.snapshot_level(row)
		var entry := _entry(int(row[1]), row[2] == true, level)
		var left := clampi(int(row[3]), 0, WallProgression.max_hp(level))
		var old: Dictionary = _wall_cells.get(cell, {})
		if old.get("family") != entry["family"] or old.get("gate") != entry["gate"]:
			changed = true
		elif old.get("level") != level or hp(cell) != left:
			repaints.append(cell)
		_hp[cell] = left
		_wall_cells[cell] = entry
	if changed:
		resolve()
	for cell in repaints:
		_paint_free(cell)


static func _entry(owner: int, gate: bool, level := 1) -> Dictionary:
	var family := WallSolver.STONE if level >= WallProgression.STONE_LEVEL else WallSolver.PALISADE
	return {"family": family, "owner": owner, "gate": gate, "level": level}


func paint_cell(cell: Vector2i) -> void:
	## Redraw one free-form wall after a chunk draw. has_wall must be true.
	var atlas := WallProgression.display_atlas(_display_atlas(cell), _wall_cells[cell]["level"])
	_map.set_cell(1, cell, TileCatalog.SOURCE_ID, atlas)
	_paint_caps(cell)
	WallImpact.refresh(_map, cell, hp(cell), _wall_cells[cell]["level"])
	GroundShadows.refresh_at(_map, cell)


func resolve() -> void:
	## Solve free-form walls, auto structure walls and tower rings as one set.
	## Repaint every cell whose piece or cap list changed, including a corner
	## that flips when a loop closes far from the edited cell.
	var all := _union()
	var outside := WallSolver.outside(all)
	var solved := WallSolver.solve(all, outside)
	var capmap := WallSolver.caps(all)
	var rings := _enclosure_walls()
	_resolve_abutments(all, rings)
	_refresh_diagonal_joins(all)
	_map._structures.sync_wall_art(all)
	for cell: Vector2i in _wall_cells:
		var name: String = solved.get(cell, "PALISADE_POST")
		var atlas: Vector2i = TileCatalog.TILES[name]["atlas"]
		var caps: Array = capmap.get(cell, [])
		var rear: Array[String] = []
		for i in WallSolver.STEPS.size():
			var neighbor: Dictionary = all.get(cell + WallSolver.STEPS[i], {})
			var ring: String = neighbor.get("ring", "")
			if ring.begins_with("N"):
				rear.append("CAP_COLLAR_" + WallSolver.SIDE[i])
		var changed: bool = (
			not _pieces.has(cell)
			or _pieces[cell] != atlas
			or caps != _caps.get(cell, [])
			or rear != _rear_caps.get(cell, [])
		)
		if rear.is_empty():
			_rear_caps.erase(cell)
		else:
			_rear_caps[cell] = rear
		_pieces[cell] = atlas
		if caps.is_empty():
			_caps.erase(cell)
		else:
			_caps[cell] = caps.duplicate()
		if changed:
			_paint_free(cell)
	for cell: Vector2i in _map._structures.auto_cells():
		if solved.has(cell):
			_map._structures.apply_solved(cell, solved[cell])


static func stone_abutment_trim(map: TileMap, cell: Vector2i, atlas: Vector2i) -> Vector2i:
	## At a joined ring, trace its original wall path through the shared masonry.
	return map._walls._abutment_trim.get(cell, atlas)


func _enclosure_walls() -> Dictionary[Vector2i, int]:
	var eligible := {}
	var plots: Dictionary = _map._structures.placements()
	for id: int in plots:
		if plots[id]["name"] in ABUTMENT_RINGS:
			eligible[id] = true
	var rings: Dictionary[Vector2i, int] = {}
	for cell: Vector2i in _map._structures.auto_cells():
		var id: int = _map._structures.placement_at(cell)
		if eligible.has(id):
			rings[cell] = id
	return rings


func _resolve_abutments(walls: Dictionary, rings: Dictionary[Vector2i, int]) -> void:
	var joins: Dictionary[Vector2i, int] = {}
	_abutment_trim.clear()
	for cell: Vector2i in rings:
		var joined := 0
		var trim := 0
		for i in WallSolver.STEPS.size():
			var next := cell + WallSolver.STEPS[i]
			if not walls.has(next):
				continue
			if rings.has(next) and rings[next] != rings[cell]:
				joined |= 1 << i
			else:
				trim |= 1 << i
		if joined == 0:
			continue
		joins[cell] = joined
		if not walls[cell].get("gate", false):
			var name: String = "WALL_" + WallSolver.MASK_TABLE[trim]
			_abutment_trim[cell] = TileCatalog.TILES[name]["atlas"]
	_refresh_abutment_art(joins)


func _refresh_abutment_art(joins: Dictionary[Vector2i, int]) -> void:
	if joins == _abutments:
		return
	_abutments = joins
	if joins.is_empty():
		if is_instance_valid(_abutment_art):
			_map.remove_child(_abutment_art)
			_abutment_art.queue_free()
			_abutment_art = null
		return
	if not is_instance_valid(_abutment_art):
		_abutment_art = Node2D.new()
		_abutment_art.name = "StoneAbutments"
		_abutment_art.draw.connect(_draw_abutments)
		_map.add_child(_abutment_art)
	_abutment_art.queue_redraw()


func _draw_abutments() -> void:
	# Draw each shared edge once, below the solved walls and their gate leaves.
	for cell: Vector2i in _abutments:
		var center := _map.map_to_local(cell)
		var joined := _abutments[cell]
		if joined & 2:
			var at := center + Vector2(4, -8)
			_abutment_art.draw_rect(Rect2(at, Vector2(8, 16)), ABUTMENT_STONE)
			_abutment_art.draw_rect(Rect2(at, Vector2(3, 16)), ABUTMENT_LIGHT)
			_abutment_art.draw_rect(Rect2(at + Vector2(0, 7), Vector2(8, 1)), ABUTMENT_MORTAR)
		if joined & 4:
			var at := center + Vector2(-8, 4)
			_abutment_art.draw_rect(Rect2(at, Vector2(16, 8)), ABUTMENT_STONE)
			_abutment_art.draw_rect(Rect2(at, Vector2(16, 3)), ABUTMENT_LIGHT)
			_abutment_art.draw_rect(Rect2(at + Vector2(6, 0), Vector2(1, 8)), ABUTMENT_MORTAR)


func _refresh_diagonal_joins(walls: Dictionary) -> void:
	var joins: Array[Array] = []
	for cell: Vector2i in walls:
		var wall: Dictionary = walls[cell]
		if not _takes_diagonal_join(wall):
			continue
		for x in [-1, 1]:
			var other := cell + Vector2i(x, 1)
			var neighbor: Dictionary = walls.get(other, {})
			if not (_wall_cells.has(cell) or _wall_cells.has(other)):
				continue
			if not _takes_diagonal_join(neighbor):
				continue
			if walls.has(cell + Vector2i(x, 0)) or walls.has(cell + Vector2i.DOWN):
				continue
			joins.append(
				[
					cell,
					other,
					wall["family"] == WallSolver.STONE,
					neighbor["family"] == WallSolver.STONE
				]
			)
	if joins == _diagonal_joins:
		return
	_diagonal_joins = joins
	if joins.is_empty():
		_map.remove_child(_diagonal_art)
		_diagonal_art.queue_free()
		_diagonal_art = null
		return
	if _diagonal_art == null:
		_diagonal_art = Node2D.new()
		_diagonal_art.name = "WallDiagonalJoins"
		_diagonal_art.draw.connect(_draw_diagonal_joins)
		_map.add_child(_diagonal_art)
	_diagonal_art.queue_redraw()


static func _takes_diagonal_join(wall: Dictionary) -> bool:
	var family: String = wall.get("family", "")
	return (
		(family == WallSolver.PALISADE or family == WallSolver.STONE)
		and not wall.get("gate", false)
		and not wall.get("hide_collar", false)
	)


func _draw_diagonal_joins() -> void:
	for join in _diagonal_joins:
		var start := _map.map_to_local(join[0]) + Vector2(0, -2)
		var end := _map.map_to_local(join[1]) + Vector2(0, -2)
		if join[2] == join[3]:
			WallJoinArt.draw_join(_diagonal_art, start, end, join[2])
		else:
			var middle := (start + end) / 2.0
			WallJoinArt.draw_join(_diagonal_art, start, middle, join[2])
			WallJoinArt.draw_join(_diagonal_art, middle, end, join[3])


func _union() -> Dictionary:
	var all := {}
	var autos: Dictionary = _map._structures.auto_cells()
	for cell: Vector2i in autos:
		all[cell] = autos[cell]
	for cell: Vector2i in _wall_cells:
		all[cell] = _wall_cells[cell]
	return all


func _paint_free(cell: Vector2i) -> void:
	_map.forget_cut(cell)
	_map._predict_cache.erase(cell)
	if not _map.is_drawn(cell):
		return
	_map.erase_cell(1, cell)
	_map.erase_cell(_WorldMap.GROUND_DECOR_LAYER, cell)
	paint_cell(cell)


func _paint_caps(cell: Vector2i) -> void:
	## One existing collar tile per stone side. Unused layers are cleared.
	var caps: Array = _caps.get(cell, [])
	var rear: Array = _rear_caps.get(cell, [])
	for i in CAP_LAYERS.size():
		var layer: int = CAP_LAYERS[i]
		if i < caps.size():
			var atlas: Vector2i = TileCatalog.TILES[caps[i]]["atlas"]
			var alt := FIRST_REAR_CAP_ALT + i if rear.has(caps[i]) else 0
			_map.set_cell(layer, cell, TileCatalog.SOURCE_ID, atlas, alt)
		elif _map.get_cell_source_id(layer, cell) != -1:
			_map.erase_cell(layer, cell)


func _erase_free(cell: Vector2i) -> void:
	RuinedSites.for_map(_map).forget_wall(cell)
	_wall_cells.erase(cell)
	_pieces.erase(cell)
	_caps.erase(cell)
	_rear_caps.erase(cell)
	_hp.erase(cell)
	WallImpact.forget(_map, cell)
	_map.tree_sprouts().untouch(cell)
	_map.invalidate_painted_cell(cell)
	_erase_tiles(cell)


func _erase_tiles(cell: Vector2i) -> void:
	if _map.get_cell_source_id(1, cell) != -1:
		_map.erase_cell(1, cell)
	for layer in CAP_LAYERS:
		if _map.get_cell_source_id(layer, cell) != -1:
			_map.erase_cell(layer, cell)


func _display_atlas(cell: Vector2i) -> Vector2i:
	## Solved piece in `_pieces`, with crack or chunk overlay when damaged (#35).
	var base: Vector2i = _pieces[cell]
	var amount: int = hp(cell)
	var maximum := WallProgression.max_hp(_wall_cells[cell]["level"])
	if amount <= 0 or amount >= maximum:
		return base
	var name := atlas_wall_name(base)
	if not (name.ends_with("_H") or name.ends_with("_V")):
		return base
	var critical_horizontal := amount <= maximum * 0.30 and name.ends_with("_H")
	var dmg := name + ("_DMG_CHUNK" if critical_horizontal else "_DMG_CRACK")
	if not TileCatalog.TILES.has(dmg):
		return base
	var atlas: Vector2i = TileCatalog.TILES[dmg]["atlas"]
	if _tile_blocks(atlas):
		return atlas
	return base


func _tile_blocks(atlas: Vector2i) -> bool:
	var src := _map.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
	if src == null or not src.has_tile(atlas):
		return false
	return src.get_tile_data(atlas, 0).get_collision_polygons_count(0) > 0


static func is_structure_wall(atlas: Vector2i) -> bool:
	var name := atlas_wall_name(atlas)
	return name.begins_with("WALL_") or name.begins_with("PALISADE_")


static func atlas_wall_name(atlas: Vector2i) -> String:
	## WALL_*, PALISADE_* or TOWER_STONE_* name at `atlas`, or "".
	for name: String in TileCatalog.TILES:
		if (
			not name.begins_with("WALL_")
			and not name.begins_with("PALISADE_")
			and not name.begins_with("TOWER_STONE_")
		):
			continue
		if TileCatalog.TILES[name]["atlas"] == atlas:
			return name
	return ""
