class_name TreeCasts
extends "res://Scripts/mechanics/structures/ground_cast.gd"
## Bakes tree and stump footprints once and keeps casts near the camera.

const CAST_LENGTH := 4
const CAMERA_PADDING := 4

static var _shared_texture: ImageTexture
static var _shapes: Dictionary[Vector2i, Shape] = {}

var _painted: Dictionary[Vector2i, Vector2i] = {}
var _dirty: Dictionary[Vector2i, bool] = {}
var _window := Rect2i()
var _ground_dirty := Rect2i()
var _rescan := true


func _init(map: TileMap) -> void:
	super(map, true)
	name = "TreeCasts"
	if _shared_texture == null:
		_load_atlas()
		_shared_texture = _texture
	else:
		_texture = _shared_texture
	_cache_swamp_land()


func _load_atlas() -> void:
	var oak := _foot(0, 6, 2, CAST_LENGTH)
	var tall := _foot(0, 5, 2, CAST_LENGTH)
	_shapes = {
		TileCatalog.TREE: oak,
		TileCatalog.TREE_BUSHY: oak,
		TileCatalog.TREE_PINE_SMALL: _foot(0, 6, 2, 3),
		TileCatalog.TREE_PINE_BOTTOM: tall,
		TileCatalog.TREE_BIRCH_BOTTOM: tall,
		TileCatalog.TREE_APPLE_BOTTOM: tall,
		TileCatalog.TREE_AUTUMN_BOTTOM: tall,
		TileCatalog.TREE_OAK_TALL_BOTTOM: tall,
		TileCatalog.TREE_BIG_OAK_BL: _foot(8, 5, 3, CAST_LENGTH),
		TileCatalog.STUMP: _foot(0, 6, 4, 2),
	}
	bake()


func _foot(x: int, y: int, half_width: int, length: int) -> Shape:
	var left := x - half_width
	var right := x + half_width
	return define_shape(
		PackedVector2Array(
			[
				Vector2(left, y - 2),
				Vector2(right, y - 2),
				Vector2(right, y + 1),
				Vector2(left, y + 1)
			]
		),
		length,
		[]
	)


func _cache_swamp_land() -> void:
	# Swamp trees grow on opaque tiles whose blue pixels are standing water.
	var tiles := _map.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
	_atlas_image = tiles.texture.get_image()
	var water := _atlas_image.get_pixelv(
		tiles.get_tile_texture_region(TileCatalog.WATER).get_center()
	)
	for atlas: Vector2i in [TileCatalog.SWAMP, TileCatalog.SWAMP_SPECIAL]:
		var tile := _atlas_image.get_region(tiles.get_tile_texture_region(atlas))
		var dry: Array[Rect2i] = []
		for y in tile.get_height():
			var start := 0
			for x in range(tile.get_width() + 1):
				if x < tile.get_width() and tile.get_pixel(x, y) != water:
					continue
				if x > start:
					dry.append(Rect2i(start, y, x - start, 1))
				start = x + 1
		_coast[atlas] = dry


static func refresh_at(map: TileMap, cell: Vector2i, ground_repainted := false) -> void:
	# Some painters invalidate before writing their tiles. Read the final state in _process.
	var casts := map.get_node_or_null("TreeCasts") as TreeCasts
	if casts == null:
		return
	if ground_repainted:
		casts._refresh(Rect2i(cell, Vector2i.ONE))
	elif casts._window.has_point(cell):
		casts._dirty[cell] = true


func _refresh(changed: Rect2i) -> void:
	if not changed.has_area():
		_rescan = true
		return
	var local := _window.grow(1).intersection(changed)
	if local.has_area():
		_ground_dirty = _ground_dirty.merge(local) if _ground_dirty.has_area() else local


func _process(_delta: float) -> void:
	if get_viewport().get_camera_2d() == null:
		return
	var view := _map.get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var first := _map.local_to_map(view.position)
	var last := _map.local_to_map(view.end)
	var visible_cells := Rect2i(first, last - first + Vector2i.ONE).grow(1)
	var window_changed := (
		not _window.encloses(visible_cells)
		or not visible_cells.grow(CAMERA_PADDING * 2).encloses(_window)
	)
	if window_changed:
		_window = visible_cells.grow(CAMERA_PADDING)
		for cell: Vector2i in _painted.keys():
			if not _window.has_point(cell):
				erase(_cast_id(cell))
				_painted.erase(cell)
	if _rescan or _ground_dirty.has_area():
		super._refresh(Rect2i() if _rescan else _ground_dirty)
	if window_changed or _rescan:
		_scan(_window)
	elif _ground_dirty.has_area():
		_scan(_window.intersection(_ground_dirty))
	_rescan = false
	_ground_dirty = Rect2i()
	for cell: Vector2i in _dirty:
		if _window.has_point(cell):
			_sync(cell)
	_dirty.clear()


func _scan(cells: Rect2i) -> void:
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			_sync(Vector2i(x, y))


func _sync(cell: Vector2i) -> void:
	var atlas := _map.get_cell_atlas_coords(1, cell)
	if not _shapes.has(atlas):
		atlas = _map.get_cell_atlas_coords(2, cell)
	var previous: Vector2i = _painted.get(cell, Vector2i(-1, -1))
	if atlas == previous:
		return
	if _shapes.has(atlas):
		place(_cast_id(cell), Vector2i(_map.map_to_local(cell)), [_shapes[atlas]])
		_painted[cell] = atlas
	elif _painted.erase(cell):
		erase(_cast_id(cell))


func _cast_id(cell: Vector2i) -> int:
	return (int(cell.x) << 32) | (int(cell.y) & 0xffffffff)


func _draw() -> void:
	_draw_indexed()
