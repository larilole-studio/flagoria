extends RefCounted
## Cached pixel casts in map coordinates. Footings can rotate independently
## of the southeast light direction, and joined footings share one mask.

const INK := Color("#3d3a5c")
const FULL_GROUND := [
	TileCatalog.GRASS_A,
	TileCatalog.GRASS_B,
	TileCatalog.GRASS_C,
	TileCatalog.GRASS_D,
	TileCatalog.SAND
]


class Cast:
	var bounds: Rect2i
	var cells: Rect2i
	var mask: Image
	var ground: Array[Vector2i] = []
	var sprite: Sprite2D


var _map: TileMap
var _casts: Dictionary[int, Cast] = {}
var _unclipped: Dictionary[Array, ImageTexture] = {}
var _coast: Dictionary[Vector2i, Image] = {}
var _atlas_image: Image


func _init(map: TileMap) -> void:
	_map = map
	_map.connect(&"ground_changed", _refresh)
	for name: String in TileCatalog.TILES:
		if name.begins_with("ISLAND_BLOB_"):
			_coast[TileCatalog.TILES[name]["atlas"]] = null


func set_cast(id: int, feet: Array[PackedVector2Array], length: int, clear: Array[Rect2i]) -> void:
	erase(id)
	var cast := Cast.new()
	cast.mask = _project(feet, length, clear, cast)
	var first := _map.local_to_map(Vector2(cast.bounds.position))
	var last := _map.local_to_map(Vector2(cast.bounds.end - Vector2i.ONE))
	cast.cells = Rect2i(first, last - first + Vector2i.ONE)
	cast.sprite = Sprite2D.new()
	cast.sprite.name = "GroundCast%d" % id
	cast.sprite.centered = false
	cast.sprite.position = Vector2(cast.bounds.position)
	cast.sprite.z_index = _map.get_layer_z_index(0)
	_map.add_child(cast.sprite)
	_casts[id] = cast
	_paint(cast)


func erase(id: int) -> void:
	if not _casts.has(id):
		return
	var sprite := _casts[id].sprite
	_map.remove_child(sprite)
	sprite.queue_free()
	_casts.erase(id)


static func _project(
	feet: Array[PackedVector2Array], length: int, clear: Array[Rect2i], cast: Cast
) -> Image:
	var extents := Rect2(feet[0][0], Vector2.ZERO)
	for foot in feet:
		for point in foot:
			extents = extents.expand(point)
	var origin := Vector2i(extents.position.floor())
	var end := Vector2i(extents.end.ceil()) + Vector2i.ONE * length
	cast.bounds = Rect2i(origin, end - origin)
	var mask := Image.create_empty(
		cast.bounds.size.x, cast.bounds.size.y, false, Image.FORMAT_RGBA8
	)
	for foot in feet:
		for y in range(origin.y, end.y - length):
			for x in range(origin.x, end.x - length):
				var center := Vector2(x + 0.5, y + 0.5)
				if Geometry2D.is_point_in_polygon(center, foot):
					for distance in range(length + 1):
						var pixel := Vector2i(x, y) - origin + Vector2i.ONE * distance
						mask.set_pixelv(pixel, INK)
	for area in clear:
		var local_area := Rect2i(area.position - origin, area.size)
		var clipped := local_area.intersection(Rect2i(Vector2i.ZERO, mask.get_size()))
		if clipped.has_area():
			mask.fill_rect(clipped, Color.TRANSPARENT)
	return mask


func _refresh(changed: Rect2i) -> void:
	for cast: Cast in _casts.values():
		if cast.cells.intersects(changed):
			_paint(cast)


func _paint(cast: Cast) -> void:
	var ground: Array[Vector2i] = []
	var fully_on_land := true
	for y in range(cast.cells.position.y, cast.cells.end.y):
		for x in range(cast.cells.position.x, cast.cells.end.x):
			var atlas := _map.get_cell_atlas_coords(0, Vector2i(x, y))
			ground.append(atlas)
			fully_on_land = fully_on_land and atlas in FULL_GROUND
	if ground == cast.ground:
		return
	cast.ground = ground
	if fully_on_land:
		# Identical masks on open ground can share a texture and draw together.
		var key := [cast.mask.get_size(), cast.mask.get_data()]
		if not _unclipped.has(key):
			_unclipped[key] = ImageTexture.create_from_image(cast.mask)
		cast.sprite.texture = _unclipped[key]
		return
	var image := cast.mask.duplicate() as Image
	var tile_size := _map.tile_set.tile_size
	var index := 0
	for y in range(cast.cells.position.y, cast.cells.end.y):
		for x in range(cast.cells.position.x, cast.cells.end.x):
			var atlas := ground[index]
			index += 1
			if atlas in FULL_GROUND:
				continue
			var corner := Vector2i(_map.map_to_local(Vector2i(x, y)) - Vector2(tile_size) / 2.0)
			var tile_at := corner - cast.bounds.position
			var area := Rect2i(tile_at, tile_size).intersection(
				Rect2i(Vector2i.ZERO, image.get_size())
			)
			if _coast.has(atlas):
				_clip_coast(image, area, tile_at, atlas)
			else:
				image.fill_rect(area, Color.TRANSPARENT)
	cast.sprite.texture = ImageTexture.create_from_image(image)


func _clip_coast(image: Image, area: Rect2i, tile_at: Vector2i, atlas: Vector2i) -> void:
	if _coast[atlas] == null:
		var source := _map.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
		if _atlas_image == null:
			_atlas_image = source.texture.get_image()
		_coast[atlas] = _atlas_image.get_region(source.get_tile_texture_region(atlas))
	var coast := _coast[atlas]
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var pixel := Vector2i(x, y)
			if coast.get_pixelv(pixel - tile_at).a == 0.0:
				image.set_pixelv(pixel, Color.TRANSPARENT)
