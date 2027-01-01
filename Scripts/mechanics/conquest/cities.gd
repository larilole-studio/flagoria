class_name Cities
extends Node2D
## Closed wall loops around a flag tower make a city (#277). For each placement
## with a team flag, a flood fill from the flag through non-barrier cells finds
## the enclosed region. Barriers are free-form walls and structure WALL_* /
## PALISADE_* cells (including gates). Tower rings are not barriers.
## Water and map edges do not close a city:
## reaching either means the region is open (design decision for #277).
## City record: tower id, wall cells, interior cells. Owner follows the tower's
## owner (capture via #274 transfers the city). Breaking the loop dissolves it.
## Boundary tint is drawn here; the minimap paints the same walls.
## In multiplayer only the host rebuilds (#498). Clients apply receive_cities.
## A late joiner gets city_snapshot from the host.

const STEPS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const CHECK_FRAMES := 15
const MAX_FLOOD := 8000
const TINT := {
	StructurePlacer.OWNER_MOBS: Color(0.61, 0.33, 0.77, 0.35),
	StructurePlacer.OWNER_NEUTRAL: Color(0.55, 0.55, 0.6, 0.35),
}
const TINT_OTHER := Color(0.88, 0.29, 0.29, 0.35)
const TRIM_BLUE := preload("res://art/flagoria/city_wall_trim_blue.png")
const TRIM_RED := preload("res://art/flagoria/city_wall_trim_red.png")
const TILE_SIZE := Vector2(16, 16)
const RuinedSites := preload("res://Scripts/world/ruined_sites.gd")

## tower id -> {"walls": Dictionary cell->true, "interior": Dictionary cell->true}
var cities: Dictionary = {}
var presentation := true
var draws := 0
var _stone_trim_cells := {}
var _trim_by_color := {"blue": TRIM_BLUE, "red": TRIM_RED}
@onready var _map: TileMap = get_node_or_null("../worldMap")
var _frames := 0
var _stamp := 0


func _ready() -> void:
	z_index = 9  # under capture bars (10), over walls
	var sessions := PlayerAppearance.sessions_for(self)
	if sessions != null:
		sessions.appearances_changed.connect(_redraw)
	for tile_name: String in TileCatalog.TILES:
		if tile_name.begins_with("WALL_") or tile_name.begins_with("ARCHER_POST_STONE_"):
			_stone_trim_cells[TileCatalog.TILES[tile_name]["atlas"]] = true


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames % CHECK_FRAMES != 0:
		return
	var changed := tick()
	# Redraw whenever cities exist so a capture retints without geometry change.
	if changed or not cities.is_empty():
		_redraw()


func on_world_cleared() -> void:
	## Call when apply_map_params clears the map so a later restore does not
	## keep stale wall cells or skip rebuild when the geometry stamp matches.
	cities.clear()
	_stamp = 0
	_redraw()


func refresh_after_structure_restore() -> void:
	## Host load path: structures are back before chunks draw; rebuild city
	## boundaries so owner tint matches a fresh host start (#525).
	_stamp = 0
	rebuild()
	_redraw()


func tick() -> bool:
	## Rebuild when walls or placements change. Returns whether the city list
	## changed. A client does not rebuild: it shows the host's snapshot.
	## Tests call this directly. The host sends the new list when it changes.
	if _map == null:
		return false
	if Interaction.multiplayer_on(multiplayer) and not multiplayer.is_server():
		return false
	var stamp := _geometry_stamp()
	if stamp == _stamp:
		return false
	_stamp = stamp
	var changed := rebuild()
	if changed and Interaction.multiplayer_on(multiplayer) and multiplayer.is_server():
		receive_cities.rpc(city_snapshot())
	return changed


func rebuild() -> bool:
	## Scan every flag tower and replace `cities`. True when the set changed.
	## A client keeps the host snapshot.
	var before := cities.duplicate(true)
	cities.clear()
	if _map == null:
		return not before.is_empty()
	if Interaction.multiplayer_on(multiplayer) and not multiplayer.is_server():
		cities = before
		return false
	var towers: Dictionary = _map._structures.towers()
	var has_free_walls: bool = not _map.free_wall_cells().is_empty()
	for id: int in towers:
		var seeds: Array = towers[id]
		var placement: Dictionary = _map._structures.placement_details(id)
		if placement["name"] == BuildCosts.CASTLE_FOUNDATION:
			continue
		var found: Dictionary
		if placement["name"] == "castle":
			found = _city_from_castle(seeds[0], placement, has_free_walls)
		else:
			found = _city_from_tower(seeds)
		if not found.is_empty():
			cities[id] = found
	return _cities_differ(before, cities)


func _city_from_castle(flag: Vector2i, placement: Dictionary, has_free_walls: bool) -> Dictionary:
	# The capture point is on the boundary. Flood from behind the gate
	# so the enclosed plot keeps contributing land score.
	var angle := FootprintOrientation.angle_rad(int(placement.get("rotation", 0)))
	var inward := Vector2i(Vector2.UP.rotated(angle).round())
	var plot := _city_from_tower([flag + inward])
	if not has_free_walls or int(placement["owner"]) <= 0:
		return plot

	var footprint: Array[Vector2i] = placement["cells"]
	var outside := {}
	for cell in footprint:
		for side in STEPS:
			var neighbor := cell + side
			if neighbor not in footprint:
				outside[neighbor] = true
	var courtyard := _city_from_tower(outside.keys())
	if courtyard.is_empty():
		return plot
	if plot.is_empty():
		return courtyard
	plot["walls"].merge(courtyard["walls"])
	plot["interior"].merge(courtyard["interior"])
	return plot


func owner_of(tower_id: int) -> int:
	## Live owner of the city for `tower_id`, or 0 when there is no such city.
	if not cities.has(tower_id):
		return 0
	return _map.placed_structures().get(tower_id, {}).get("owner", 0)


func city_snapshot() -> Array:
	## `[tower id, wall cells, interior cells]` for every city, id order.
	## The join snapshot and each live update use this.
	var out := []
	var ids := cities.keys()
	ids.sort()
	for id in ids:
		var walls: Array = []
		for cell: Vector2i in cities[id]["walls"]:
			walls.append(cell)
		var interior: Array = []
		for cell: Vector2i in cities[id]["interior"]:
			interior.append(cell)
		out.append([int(id), walls, interior])
	return out


func sync_to_peer(peer_id: int) -> void:
	## Host: send the current cities to a peer that just joined.
	if multiplayer.is_server():
		receive_cities.rpc_id(peer_id, city_snapshot())


@rpc("authority", "reliable", "call_remote")
func receive_cities(entries: Array) -> void:
	## City list the host decided. Ignored unless peer 1 sent it.
	if multiplayer.get_remote_sender_id() != 1:
		return
	cities.clear()
	for entry in entries:
		if not entry is Array or entry.size() < 3:
			continue
		var walls := {}
		var interior := {}
		for cell in entry[1]:
			if cell is Vector2i:
				walls[cell] = true
		for cell in entry[2]:
			if cell is Vector2i:
				interior[cell] = true
		cities[int(entry[0])] = {"walls": walls, "interior": interior}
	_stamp = _geometry_stamp()
	_redraw()


func _city_from_tower(flags: Array) -> Dictionary:
	## Flood from the tower's flag cells. Empty when the region escapes to
	## water or past the map edge, or when no wall barrier bounds it.
	if flags.is_empty():
		return {}
	var interior := {}
	var todo: Array[Vector2i] = []
	for f in flags:
		todo.append(f)
	var escaped := false
	while not todo.is_empty():
		var cell: Vector2i = todo.pop_back()
		if interior.has(cell) or _is_barrier(cell):
			continue
		if _is_escape(cell):
			escaped = true
			break
		interior[cell] = true
		if interior.size() > MAX_FLOOD:
			escaped = true
			break
		for s in STEPS:
			todo.append(cell + s)
	if escaped or interior.is_empty():
		return {}
	var walls := {}
	for cell: Vector2i in interior:
		for s in STEPS:
			var n: Vector2i = cell + s
			if _is_barrier(n):
				walls[n] = true
	if walls.is_empty():
		return {}
	return {"walls": walls, "interior": interior}


func _is_barrier(cell: Vector2i) -> bool:
	return _map.has_wall(cell) or WallBuilder.is_structure_wall(_map.structure_object_at(cell))


func _is_escape(cell: Vector2i) -> bool:
	## Water / non-walkable ground, or past the archipelago world bound.
	var e: int = _map.archipelago_world_extent
	if _map.archipelago_spacing > 0 and e > 0 and (absi(cell.x) > e or absi(cell.y) > e):
		return true
	var p: Array = _map.predict_cell(cell)
	return not _map.ground_is_walkable(p[0])


func _geometry_stamp() -> int:
	var wall_cells: Array = _map.free_wall_cells()
	var h := wall_cells.size() * 10007
	for cell: Vector2i in wall_cells:
		h = ((h * 31) + cell.x * 131 + cell.y) & 0x7fffffff
	var placed: Dictionary = _map.placed_structures()
	h = (h + placed.size() * 99991) & 0x7fffffff
	for id in placed:
		var placement: Dictionary = placed[id]
		var a: Vector2i = placement.anchor
		var kind_hash := hash(placement.name)
		h = (
			((h * 17) + id * 101 + a.x * 13 + a.y + int(placement.owner) * 7919 + kind_hash)
			& 0x7fffffff
		)
	return h


func _cities_differ(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return true
	for id in a:
		if not b.has(id):
			return true
		if a[id]["walls"].size() != b[id]["walls"].size():
			return true
		if a[id]["interior"].size() != b[id]["interior"].size():
			return true
	return false


func _trim_atlas(color: String) -> Texture2D:
	if not _trim_by_color.has(color):
		# The blue atlas contains only the dark and base bands on transparent pixels.
		var image := TRIM_BLUE.get_image()
		var dark: Color = PlayerAppearance.cloth("blue")[0]
		var ramp := PlayerAppearance.cloth(color)
		for y in image.get_height():
			for x in image.get_width():
				var pixel := image.get_pixel(x, y)
				if pixel.a > 0:
					image.set_pixel(x, y, ramp[0] if pixel.is_equal_approx(dark) else ramp[1])
		_trim_by_color[color] = ImageTexture.create_from_image(image)
	return _trim_by_color[color]


func _redraw() -> void:
	if presentation:
		queue_redraw()


func _draw() -> void:
	draws += 1
	if not presentation or _map == null:
		return
	var placed: Dictionary = _map.placed_structures()
	var sites = RuinedSites.for_map(_map)
	for id: int in cities:
		var owner: int = placed.get(id, {}).get("owner", 0)
		if owner == 0 and (sites.is_pending_castle(id) or sites.is_pending_satellite(id)):
			continue
		var colour: Color = TINT.get(owner, TINT_OTHER)
		var trim: Texture2D
		if owner > 0:
			var color: String = PlayerAppearance.for_node(self, owner)["color"]
			trim = _trim_atlas(color)
			colour = Color(PlayerAppearance.cloth(color)[1], 0.35)
		var walls: Dictionary = cities[id]["walls"]
		for cell: Vector2i in walls:
			if _map.get_cell_alternative_tile(1, cell) == StructurePlacer.INVISIBLE_COLLISION_TILE:
				continue
			if owner > 0 and _draw_trim(cell, trim):
				continue
			draw_rect(_wall_rect(cell), colour)
		if owner > 0:
			for cell: Vector2i in _diagonal_walls(walls, cities[id]["interior"]):
				_draw_trim(cell, trim)


func _wall_rect(cell: Vector2i) -> Rect2:
	var centre := to_local(_map.to_global(_map.map_to_local(cell)))
	return Rect2(centre - TILE_SIZE / 2, TILE_SIZE)


func _draw_trim(cell: Vector2i, trim: Texture2D) -> bool:
	var atlas := _map.get_cell_atlas_coords(1, cell)
	if (
		not _stone_trim_cells.has(atlas)
		or _map.get_cell_alternative_tile(1, cell) == StructurePlacer.INVISIBLE_COLLISION_TILE
	):
		return false
	atlas = WallBuilder.stone_abutment_trim(_map, cell, atlas)
	draw_texture_rect_region(trim, _wall_rect(cell), Rect2(Vector2(atlas) * TILE_SIZE, TILE_SIZE))
	return true


func _diagonal_walls(walls: Dictionary, interior: Dictionary) -> Dictionary:
	# A convex corner can touch the city only diagonally. Paint it when both
	# adjacent arms bound that same interior tile, keeping the city data intact.
	var diagonal := {}
	for cell: Vector2i in walls:
		for step: Vector2i in STEPS:
			var corner := cell + step
			if walls.has(corner) or diagonal.has(corner):
				continue
			var side := Vector2i(step.y, step.x)
			if (
				(walls.has(corner + side) and interior.has(cell + side))
				or (walls.has(corner - side) and interior.has(cell - side))
			):
				diagonal[corner] = true
	return diagonal
