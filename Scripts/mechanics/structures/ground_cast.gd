extends Node2D
## Draws shared southeast cast textures on the ground canvas.

const NIGHT_OPACITY := 0.25
const FADE_SECONDS := 0.25
const NIGHT_WEIGHT_STEP := 1.0 / 64.0

const INK := Color("#3d3a5c")
const FULL_GROUND := [
	TileCatalog.GRASS_A,
	TileCatalog.GRASS_B,
	TileCatalog.GRASS_C,
	TileCatalog.GRASS_D,
	TileCatalog.SAND,
]


class Shape:
	var bounds: Rect2i
	var region: Rect2i


class Cast:
	var origin: Vector2i
	var shapes: Array[Shape]
	var cells: Rect2i
	var regions: Array = []
	var excluded_cells: Array[Vector2i]


var _map: TileMap
var _fades_at_night: bool
var _clock: Node
var _casts: Dictionary[int, Cast] = {}
var _masks: Dictionary[Shape, Image] = {}
var _texture: ImageTexture
var _coast: Dictionary[Vector2i, Array] = {}
var _atlas_image: Image


func _init(map: TileMap, fade_at_night := false) -> void:
	_map = map
	_fades_at_night = fade_at_night
	name = "GroundCasts"
	z_index = _map.get_layer_z_index(0)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_map.ground_changed.connect(_refresh)
	for tile_name: String in TileCatalog.TILES:
		if (
			tile_name.begins_with("ISLAND_BLOB_")
			or tile_name.begins_with("GRASS_EDGE_")
			or tile_name.begins_with("GRASS_CORNER_")
		):
			_coast[TileCatalog.TILES[tile_name]["atlas"]] = []


func _ready() -> void:
	if not _fades_at_night:
		return
	_clock = get_node("/root/DayNight")
	update_day_night_opacity()
	var timer := Timer.new()
	timer.wait_time = FADE_SECONDS
	timer.timeout.connect(update_day_night_opacity)
	add_child(timer)
	timer.start()


func update_day_night_opacity() -> bool:
	## Return whether the canvas item's opacity changed.
	var weight := 0.0
	if _clock.enabled and _clock.synced:
		weight = snappedf(_clock.night_weight(_clock.elapsed), NIGHT_WEIGHT_STEP)
	var opacity := lerpf(1.0, NIGHT_OPACITY, weight)
	if self_modulate.a == opacity:
		return false
	self_modulate.a = opacity
	return true


func define_shape(foot: PackedVector2Array, length: int, clear: Array[Rect2i]) -> Shape:
	var extents := Rect2(foot[0], Vector2.ZERO)
	for point: Vector2 in foot:
		extents = extents.expand(point)
	var origin := Vector2i(extents.position.floor())
	var end := Vector2i(extents.end.ceil())
	var result := Shape.new()
	result.bounds = Rect2i(origin, end + Vector2i.ONE * length - origin)
	var mask := Image.create_empty(
		result.bounds.size.x, result.bounds.size.y, false, Image.FORMAT_RGBA8
	)
	for y in range(origin.y, end.y):
		for x in range(origin.x, end.x):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), foot):
				for distance in range(length + 1):
					mask.set_pixelv(Vector2i(x, y) - origin + Vector2i.ONE * distance, INK)
	for area: Rect2i in clear:
		var clipped := Rect2i(area.position - origin, area.size).intersection(
			Rect2i(Vector2i.ZERO, mask.get_size())
		)
		if clipped.has_area():
			mask.fill_rect(clipped, Color.TRANSPARENT)
	_masks[result] = mask
	return result


func bake() -> void:
	const ATLAS_WIDTH := 1024
	var cursor := Vector2i.ZERO
	var size := Vector2i.ZERO
	for piece: Shape in _masks:
		if cursor.x + piece.bounds.size.x > ATLAS_WIDTH:
			cursor = Vector2i(0, size.y)
		piece.region = Rect2i(cursor, piece.bounds.size)
		cursor.x = piece.region.end.x
		size = size.max(piece.region.end)
	var atlas := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for piece: Shape in _masks:
		atlas.blit_rect(
			_masks[piece], Rect2i(Vector2i.ZERO, piece.region.size), piece.region.position
		)
	_texture = ImageTexture.create_from_image(atlas)
	_masks.clear()


func place(
	id: int, origin: Vector2i, shapes: Array[Shape], excluded_cells: Array[Vector2i] = []
) -> void:
	var cast := Cast.new()
	cast.origin = origin
	cast.shapes = shapes
	cast.excluded_cells = excluded_cells
	var bounds := shapes[0].bounds
	for piece: Shape in shapes:
		bounds = bounds.merge(piece.bounds)
	cast.cells = _cells_for(Rect2i(bounds.position + origin, bounds.size))
	_casts[id] = cast
	_clip(cast)
	queue_redraw()


func erase(id: int) -> void:
	if _casts.erase(id):
		queue_redraw()


func _cells_for(bounds: Rect2i) -> Rect2i:
	var first := _map.local_to_map(Vector2(bounds.position))
	var last := _map.local_to_map(Vector2(bounds.end - Vector2i.ONE))
	return Rect2i(first, last - first + Vector2i.ONE)


func _refresh(changed: Rect2i) -> void:
	for cast: Cast in _casts.values():
		if not changed.has_area() or cast.cells.intersects(changed):
			_clip(cast)
			queue_redraw()


func _clip(cast: Cast) -> void:
	cast.regions.clear()
	for piece: Shape in cast.shapes:
		var bounds := Rect2i(piece.bounds.position + cast.origin, piece.bounds.size)
		cast.regions.append(_regions(bounds, cast.excluded_cells))


func _regions(bounds: Rect2i, excluded_cells: Array[Vector2i]) -> Array[Rect2i]:
	var cells := _cells_for(bounds)
	var tile_size := _map.tile_set.tile_size
	var regions: Array[Rect2i] = []
	var full := true
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var cell := Vector2i(x, y)
			if cell in excluded_cells:
				full = false
				continue
			var atlas := _map.get_cell_atlas_coords(0, cell)
			var corner := Vector2i(_map.map_to_local(cell) - Vector2(tile_size) / 2.0)
			if atlas in FULL_GROUND:
				regions.append(bounds.intersection(Rect2i(corner, tile_size)))
				continue
			var land := _coast_regions(atlas)
			if land.size() == 1 and land[0] == Rect2i(Vector2i.ZERO, tile_size):
				regions.append(bounds.intersection(Rect2i(corner, tile_size)))
				continue
			full = false
			for part: Rect2i in land:
				var clipped := bounds.intersection(Rect2i(corner + part.position, part.size))
				if clipped.has_area():
					regions.append(clipped)
	if full:
		return [bounds]
	return regions


func _coast_regions(atlas: Vector2i) -> Array:
	if not _coast.has(atlas):
		return []
	var regions: Array = _coast[atlas]
	if not regions.is_empty():
		return regions
	var source := _map.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
	if _atlas_image == null:
		_atlas_image = source.texture.get_image()
	var tile := _atlas_image.get_region(source.get_tile_texture_region(atlas))
	if tile.detect_alpha() == Image.ALPHA_NONE:
		regions.append(Rect2i(Vector2i.ZERO, tile.get_size()))
		return regions
	for y in tile.get_height():
		var start := -1
		for x in range(tile.get_width() + 1):
			if x < tile.get_width() and tile.get_pixel(x, y).a > 0.0:
				if start < 0:
					start = x
			elif start >= 0:
				regions.append(Rect2i(start, y, x - start, 1))
				start = -1
	return regions


func _draw() -> void:
	for cast: Cast in _casts.values():
		for index in cast.shapes.size():
			var piece := cast.shapes[index]
			var origin := cast.origin + piece.bounds.position
			for region: Rect2i in cast.regions[index]:
				var uv := Rect2i(piece.region.position + region.position - origin, region.size)
				draw_texture_rect_region(_texture, Rect2(region), Rect2(uv))


func _draw_indexed() -> void:
	# Submit all visible atlas regions as one indexed draw.
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var atlas_size := _texture.get_size()
	for cast: Cast in _casts.values():
		for index in cast.shapes.size():
			var shape := cast.shapes[index]
			var origin := cast.origin + shape.bounds.position
			for region: Rect2i in cast.regions[index]:
				var uv := Vector2(shape.region.position + region.position - origin) / atlas_size
				var span := Vector2(region.size) / atlas_size
				var offset := points.size()
				indices.append_array(
					[offset, offset + 1, offset + 2, offset, offset + 2, offset + 3]
				)
				(
					points
					. append_array(
						[
							Vector2(region.position),
							Vector2(region.end.x, region.position.y),
							Vector2(region.end),
							Vector2(region.position.x, region.end.y),
						]
					)
				)
				uvs.append_array([uv, uv + Vector2(span.x, 0), uv + span, uv + Vector2(0, span.y)])
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(
			get_canvas_item(),
			indices,
			points,
			PackedColorArray([Color.WHITE]),
			uvs,
			PackedInt32Array(),
			PackedFloat32Array(),
			_texture.get_rid()
		)
