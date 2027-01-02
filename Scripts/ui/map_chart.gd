class_name MapChart
extends Node
## Tracks and paints explored ground for the parchment map. Saves restore the chart.

signal chart_changed
signal chart_cleared
signal cells_revealed(center: Vector2i)
const HERO := {
	"Up": preload("res://art/ui/map/ui_map_marker_hero_up.png"),
	"Right": preload("res://art/ui/map/ui_map_marker_hero_right.png"),
	"Down": preload("res://art/ui/map/ui_map_marker_hero_down.png"),
	"Left": preload("res://art/ui/map/ui_map_marker_hero_left.png"),
}
const WorldChunks := preload("res://Scripts/world/world_chunks.gd")
const CELL_PX := 2
const CHECK_FRAMES := 15  ## physics frames between reveals
const REPLAY_USECS := 3000
const WORLD_PATH := "/root/Flagoria/World"
const HERO_ANCHOR := Vector2i(8, 8)  ## marker pixel that sits on the hero's cell

# Palette (cartoon v1.1).
const SKY := Color("7cc8f2")
const SKY_DEEP := Color("4a8fd6")
const THATCH := Color("e8c968")
const GRASS := Color("6fbf3a")
const GRASS_HI := Color("b6e04c")
const GRASS_DARK := Color("3f8a3c")
const LEAF_DEEP := Color("24604a")
const STONE := Color("8e97a3")
const GOLD := Color("f2b632")
const INK := Color("2a2238")
const CITY_HOST := Color("3b70e0")
const CITY_MOBS := Color("9b54c4")
const CITY_NEUTRAL := Color("8c8c99")
const CITY_OTHER := Color("e04a4a")
const RuinedSites := preload("res://Scripts/world/ruined_sites.gd")
const RUIN_MARKER := ["##     ##", "###   ###", "###  ####", "#########", "#### ####", "###   ###"]
const OCCUPIED_RUIN_MARKER := [
	"##  #  ##", "### # ###", "#### ####", "#########", "#### ####", "###   ###"
]
const CASTLE_MARKER := [
	"## ## ## ", "######## ", "######## ", "######## ", "###  ### ", "###  ### "
]

## Terrain kinds kept per cell (stored + 1, 0 = not looked up yet).
enum Kind { WATER, SAND, SWAMP, PINE, TREE, BUSH, STONES, FLOWER, GRASS }
const _SHORE_KNOWN := 0x40
const _SHORE := 0x80
const _KIND_BITS := 0x0f
const _SIDES := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]

const _NEIGHBOURS := [
	Vector2i(-1, -1),
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(-1, 0),
	Vector2i(1, 0),
	Vector2i(-1, 1),
	Vector2i(0, 1),
	Vector2i(1, 1)
]

var explored := ExploredMap.new()
var hero_cell := Vector2i.ZERO
var facing := "Down"

var _textures := {}  ## chunk (Vector2i) -> ImageTexture
var _images := {}  ## chunk (Vector2i) -> Image behind its texture
var _terrain := {}  ## chunk (Vector2i) -> PackedByteArray, a Kind per cell, see _cell_info
var _defer_chunk_images := false
var _castles: Dictionary[Vector2i, int] = {}
var _next_castle_sample := 0
var _frames := 0
var _last_sample := Vector2i.MAX  ## hero cell at the previous tick
var _replay_chunks: Array[Vector2i] = []
var _replay_column := 0


func _ready() -> void:
	set_process(false)
	var map := _map()
	if map:
		map.ground_changed.connect(_on_ground_changed)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames % CHECK_FRAMES == 0:
		tick()


func tick() -> void:
	## Reveals the cells around the local hero.
	var player := local_player()
	if player == null:
		return
	var map := _map()
	if not map.player_spawned:
		return  # a client's hero waits at the origin until it is placed
	var health := player.get_node_or_null("Health") as PlayerHealth
	if health and health.is_dead():
		return
	hero_cell = _cell_of(player)
	facing = player.lastAnimDirection
	# Reveal only when two ticks in a row agree, so the spot a joining hero
	# passes through before it is placed (or a respawn jump) is not revealed.
	var steady := (
		_last_sample != Vector2i.MAX
		and (
			(hero_cell - _last_sample).length_squared()
			<= ExploredMap.REVEAL_RADIUS * ExploredMap.REVEAL_RADIUS
		)
	)
	_last_sample = hero_cell
	if not steady:
		return
	reveal_around(hero_cell)
	chart_changed.emit()


func reveal_around(cell: Vector2i) -> void:
	## Reveals the cells around cell and paints them into the chunk images.
	var fresh := explored.reveal_cells(cell)
	if fresh.is_empty():
		return
	var fresh_set := {}
	for c in fresh:
		fresh_set[c] = true
	var dirty := {}
	for c in fresh:
		var chunk := ExploredMap.chunk_of(c)
		var img: Image = _images.get(chunk)
		if img == null and not _defer_chunk_images:
			img = _blank_image()
			_images[chunk] = img
		if img != null:
			dirty[chunk] = img
			if not _paint_cell(img, c):
				continue
		for side: Vector2i in _SIDES:
			var neighbour: Vector2i = c + side
			if fresh_set.has(neighbour):
				continue
			var neighbour_chunk := ExploredMap.chunk_of(neighbour)
			var neighbour_img: Image = _images.get(neighbour_chunk)
			if (
				neighbour_img != null
				and explored.is_explored(neighbour)
				and (img != null or _is_water(c))
				and not _is_water(neighbour)
			):
				_ink_edge(neighbour_img, _local_pixel(neighbour), -side)
				dirty[neighbour_chunk] = neighbour_img
	for chunk in dirty:
		var tex: ImageTexture = _textures.get(chunk)
		if tex:
			tex.update(dirty[chunk])
		else:
			_textures[chunk] = ImageTexture.create_from_image(dirty[chunk])
	cells_revealed.emit(cell)


func restore_chart(chunks: Dictionary, merge := false) -> void:
	## Restore chunk bitsets, optionally keeping cells revealed while joining.
	if merge:
		explored.merge_chunks(chunks)
	else:
		explored.replace_chunks(chunks)
	for bucket in [_textures, _images, _terrain]:
		bucket.clear()
	_defer_chunk_images = merge
	_last_sample = Vector2i.MAX
	if not merge:
		for chunk in explored.chunks():
			chunk_texture(chunk)
	chart_changed.emit()


func restore_rejoin_chart(chunks: Dictionary) -> void:
	set_process(false)
	restore_chart(chunks, true)
	_replay_chunks.assign(explored.chunks())
	_replay_column = 0


func prepare_rejoin_spawn(player: Node2D) -> void:
	if _replay_chunks.is_empty():
		return
	var camera := player.get_node("Camera2D") as Camera2D
	camera.reset_smoothing()
	camera.force_update_scroll()
	var map := _map() as TileMap
	WorldChunks.restore_visible_ground(map, map.to_local(player.global_position))
	map.update_internals()
	var origin := ExploredMap.chunk_of(_cell_of(player))
	_replay_chunks.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return (a - origin).length_squared() > (b - origin).length_squared()
	)
	set_process.call_deferred(true)


func _process(_delta: float) -> void:
	var map := _map() as TileMap
	var deadline := Time.get_ticks_usec() + REPLAY_USECS
	while not _replay_chunks.is_empty() and Time.get_ticks_usec() < deadline:
		WorldChunks.restore_explored_column(map, explored, _replay_chunks.back(), _replay_column)
		_replay_column += 1
		if _replay_column == ExploredMap.CHUNK:
			_replay_chunks.pop_back()
			_replay_column = 0
	if _replay_chunks.is_empty():
		set_process(false)


func local_player() -> Node2D:
	var world := get_node_or_null(WORLD_PATH)
	if world == null:
		return null
	var player := world.get_node_or_null(str(multiplayer.get_unique_id())) as Node2D
	if player == null or player.get("lastAnimDirection") == null:
		return null  # a stand-in node with the hero's name is not a hero
	return player


func chunk_texture(chunk: Vector2i) -> ImageTexture:
	var texture: ImageTexture = _textures.get(chunk)
	if texture == null and not explored.chunk_bits(chunk).is_empty():
		var image := render_chunk(chunk)
		texture = ImageTexture.create_from_image(image)
		_images[chunk] = image
		_textures[chunk] = texture
	return texture


func chunk_image(chunk: Vector2i) -> Image:
	## The image behind chunk's texture, as painted so far.
	return _images.get(chunk)


func render_chunk(chunk: Vector2i) -> Image:
	## The chunk's explored cells drawn from scratch, 2 x 2 pixels each;
	## unexplored cells stay transparent so the mist below shows through.
	## The incremental images from reveal_around match this pixel for pixel.
	var img := _blank_image()
	var origin := chunk * ExploredMap.CHUNK
	for ly in ExploredMap.CHUNK:
		for lx in ExploredMap.CHUNK:
			var cell := origin + Vector2i(lx, ly)
			if explored.is_explored(cell):
				_paint_cell(img, cell)
	return img


func _paint_cell(img: Image, cell: Vector2i) -> bool:
	var info := _cell_info(cell, true)
	var kind := (info & _KIND_BITS) - 1
	var shore := info & _SHORE != 0
	var local := _local_pixel(cell)
	var world := cell * CELL_PX
	if kind == Kind.SWAMP or kind == Kind.TREE or kind == Kind.FLOWER:
		for sy in CELL_PX:
			for sx in CELL_PX:
				var colour := kind_colour(kind, shore, cell, world.x + sx, world.y + sy)
				img.set_pixel(local.x + sx, local.y + sy, colour)
	else:
		var colour := kind_colour(kind, shore, cell, world.x, world.y)
		img.fill_rect(Rect2i(local, Vector2i.ONE * CELL_PX), colour)
	if kind != Kind.WATER:
		for side: Vector2i in _SIDES:
			var neighbour := cell + side
			if explored.is_explored(neighbour) and _is_water(neighbour):
				_ink_edge(img, local, side)
	return kind == Kind.WATER


static func _local_pixel(cell: Vector2i) -> Vector2i:
	return Vector2i(posmod(cell.x, ExploredMap.CHUNK), posmod(cell.y, ExploredMap.CHUNK)) * CELL_PX


func _ink_edge(img: Image, local: Vector2i, side: Vector2i) -> void:
	var corner := local + side.max(Vector2i.ZERO) * (CELL_PX - 1)
	var size := Vector2i.ONE * CELL_PX - side.abs() * (CELL_PX - 1)
	img.fill_rect(Rect2i(corner, size), INK)


func _cell_info(cell: Vector2i, need_shore: bool = false) -> int:
	## Kind + 1 of cell, with _SHORE set on water next to land once
	## need_shore has asked for it. Looked up from the map once per cell.
	var chunk := ExploredMap.chunk_of(cell)
	var bytes: PackedByteArray = _terrain.get(chunk, PackedByteArray())
	if bytes.is_empty():
		bytes.resize(ExploredMap.CHUNK * ExploredMap.CHUNK)
	var i := (
		posmod(cell.y, ExploredMap.CHUNK) * ExploredMap.CHUNK + posmod(cell.x, ExploredMap.CHUNK)
	)
	var info := bytes[i]
	if info == 0:
		info = kind_of(_map().predict_cell(cell)) + 1
		bytes[i] = info
		_terrain[chunk] = bytes
	if need_shore and info == Kind.WATER + 1:
		info |= _SHORE_KNOWN
		if _touches_land(cell):
			info |= _SHORE
		bytes = _terrain[chunk]
		bytes[i] = info
		_terrain[chunk] = bytes
	return info


func _is_water(cell: Vector2i) -> bool:
	return _cell_info(cell) & _KIND_BITS == Kind.WATER + 1


static func kind_of(p: Array) -> int:
	## The map Kind of a predicted [ground, top].
	var ground: Vector2i = p[0]
	if ground == TileCatalog.WATER:
		return Kind.WATER
	if ground == TileCatalog.SAND:
		return Kind.SAND
	if ground == TileCatalog.SWAMP or ground == TileCatalog.SWAMP_SPECIAL:
		return Kind.SWAMP
	match p[1]:
		TileCatalog.PINE:
			return Kind.PINE
		TileCatalog.TREE, TileCatalog.TREE_BUSHY, TileCatalog.TREE_BIRCH_BOTTOM, TileCatalog.TREE_BIRCH_TOP:
			return Kind.TREE
		TileCatalog.BUSH:
			return Kind.BUSH
		TileCatalog.STONES:
			return Kind.STONES
		TileCatalog.FLOWER:
			return Kind.FLOWER
	return Kind.GRASS


static func kind_colour(kind: int, shore: bool, cell: Vector2i, px: int, py: int) -> Color:
	match kind:
		Kind.WATER:
			return SKY if shore else SKY_DEEP
		Kind.SAND:
			return THATCH
		Kind.SWAMP:
			return SKY_DEEP if (px * 2 + py) % 5 == 0 else GRASS_DARK
		Kind.PINE:
			return LEAF_DEEP
		Kind.TREE:
			return GRASS if posmod(px, CELL_PX) == 0 and posmod(py, CELL_PX) == 0 else GRASS_DARK
		Kind.BUSH:
			return GRASS_DARK
		Kind.STONES:
			return STONE
		Kind.FLOWER:
			if posmod(px, 2) == 0 and posmod(py, 2) == 1:
				return GOLD
	return GRASS_HI if _hash01(cell) < 0.12 else GRASS


func castle_markers() -> Dictionary[Vector2i, int]:
	var markers: Dictionary[Vector2i, int] = {}
	var map := _map()
	if map == null:
		return markers
	for placement: Dictionary in map.placed_structures().values():
		var owner: int = placement.owner
		if placement.name == "castle" or placement.name == "castle_foundation":
			markers[placement.anchor] = owner
	return markers


func occupied_ruin_markers() -> Dictionary[Vector2i, bool]:
	var map := _map()
	return RuinedSites.for_map(map).occupied_anchors() if map != null else {}


func paint_landmarks(target: CanvasItem, origin: Vector2, window: Vector2, cell_px: int) -> void:
	var top_left := Vector2i((origin / float(cell_px)).floor())
	paint_city_walls(target, top_left, Vector2i(window), cell_px)
	if _frames >= _next_castle_sample:
		_castles = castle_markers()
		_next_castle_sample = _frames + CHECK_FRAMES
	var local_peer := multiplayer.get_unique_id()
	var garrisons := occupied_ruin_markers()
	for cell: Vector2i in _castles:
		var owner: int = _castles[cell]
		var neutral := owner == StructurePlacer.OWNER_NEUTRAL
		if not neutral and not explored.is_explored(cell):
			continue
		var at := ((Vector2(cell) + Vector2(0.5, 0.5)) * cell_px - origin).round()
		if not Rect2(Vector2.ZERO, window).grow(6).has_point(at):
			continue
		var glyph := RUIN_MARKER if neutral else CASTLE_MARKER
		var colour := CITY_NEUTRAL
		if garrisons.has(cell):
			glyph = OCCUPIED_RUIN_MARKER
			colour = CITY_MOBS
		elif not neutral:
			if owner == StructurePlacer.OWNER_MOBS:
				colour = CITY_MOBS
			else:
				colour = CITY_HOST if owner == local_peer else CITY_OTHER
		for y in glyph.size():
			var row: String = glyph[y]
			for x in row.length():
				if row[x] == "#":
					var pixel := at + Vector2(x - 4, y - 5)
					target.draw_rect(Rect2(pixel - Vector2.ONE, Vector2(3, 3)), INK)
		for y in glyph.size():
			var row: String = glyph[y]
			for x in row.length():
				if row[x] == "#":
					target.draw_rect(Rect2(at + Vector2(x - 4, y - 5), Vector2.ONE), colour)


func paint_building_alerts(
	target: CanvasItem, origin: Vector2, window: Vector2, cell_px: int
) -> void:
	var alerts := get_node_or_null("../BuildingAlerts") as BuildingAlerts
	if alerts != null:
		alerts.draw_markers(target, origin, cell_px, Rect2(Vector2.ZERO, window))


func paint_city_walls(
	target: CanvasItem, top_left: Vector2i, window_size: Vector2i, cell_px: int = CELL_PX
) -> void:
	## Owner-coloured city wall cells over an explored window (#277).
	var cities: Cities = get_node_or_null(WORLD_PATH + "/Cities")
	if cities == null or cities.cities.is_empty():
		return
	var map := _map()
	if map == null:
		return
	var placed: Dictionary = map.placed_structures()
	for id: int in cities.cities:
		var owner: int = placed.get(id, {}).get("owner", 0)
		var colour: Color = (
			CITY_HOST
			if owner == 1
			else (
				CITY_MOBS
				if owner == StructurePlacer.OWNER_MOBS
				else (CITY_NEUTRAL if owner == StructurePlacer.OWNER_NEUTRAL else CITY_OTHER)
			)
		)
		for cell: Vector2i in cities.cities[id]["walls"]:
			if not explored.is_explored(cell):
				continue
			var local := (cell - top_left) * cell_px
			if (
				local.x < -cell_px
				or local.y < -cell_px
				or local.x >= window_size.x
				or local.y >= window_size.y
			):
				continue
			target.draw_rect(Rect2(Vector2(local), Vector2(cell_px, cell_px)), colour)


func _on_ground_changed(cells: Rect2i) -> void:
	if cells.size != Vector2i.ZERO:
		return
	_replay_chunks.clear()
	set_process(false)
	explored.clear()
	_castles.clear()
	_next_castle_sample = 0
	_textures.clear()
	_images.clear()
	_terrain.clear()
	_defer_chunk_images = false
	_last_sample = Vector2i.MAX
	chart_cleared.emit()
	chart_changed.emit()


func _map() -> Node:
	return get_node_or_null(WORLD_PATH + "/worldMap")


func _cell_of(player: Node2D) -> Vector2i:
	var map := _map()
	return map.local_to_map(map.to_local(player.global_position))


func _touches_land(cell: Vector2i) -> bool:
	for d in _NEIGHBOURS:
		if not _is_water(cell + d):
			return true
	return false


func _blank_image() -> Image:
	return Image.create(
		ExploredMap.CHUNK * CELL_PX, ExploredMap.CHUNK * CELL_PX, false, Image.FORMAT_RGBA8
	)


static func _hash01(cell: Vector2i) -> float:
	var h := (cell.x * 374761393 + cell.y * 668265263 + 3 * 2147483647) & 0xffffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
	return float(h ^ (h >> 16)) / 4294967296.0
