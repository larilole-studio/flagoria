class_name GroundShadows
extends Node2D
## Static silhouette textures share one ground layer and one clock multiplier.

const TILE_SIZE := 16
const SLOT_SIZE := 64
const ATLAS := preload("res://art/flagoria/flagoria_tiles_v4_shadow.png")
const ANCHORS_PATH := "res://data/shadows/anchors.json"

static var _tile_set: TileSet
static var _atlas_source: TileSetAtlasSource
static var _siblings: Dictionary[String, Texture2D] = {}

var _map: TileMap
var _tiles := TileMapLayer.new()
var _sprites: Dictionary[int, Sprite2D] = {}
var _clock: Node


func _init(map: TileMap) -> void:
	_map = map
	name = "GroundShadows"
	z_index = map.get_layer_z_index(0)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _tile_set == null:
		_load_atlas()
	_tiles.tile_set = _tile_set
	_tiles.collision_enabled = false
	_tiles.navigation_enabled = false
	add_child(_tiles)


func _ready() -> void:
	_map.ground_changed.connect(_refresh)
	_clock = get_node("/root/DayNight")
	_update_opacity(_clock.shadow_opacity())
	_clock.shadow_opacity_changed.connect(_update_opacity)


func _update_opacity(opacity: float) -> void:
	modulate.a = opacity


static func for_map(map: TileMap) -> GroundShadows:
	return map.get_node_or_null("GroundShadows") as GroundShadows


static func refresh_at(map: TileMap, cell: Vector2i, deferred := false) -> void:
	var layer := for_map(map)
	if layer == null:
		return
	if deferred:
		layer.refresh_tile.call_deferred(cell)
	else:
		layer.refresh_tile(cell)


static func _load_atlas() -> void:
	_tile_set = TileSet.new()
	_tile_set.tile_size = Vector2i.ONE * TILE_SIZE
	_atlas_source = TileSetAtlasSource.new()
	_atlas_source.texture = ATLAS
	_atlas_source.texture_region_size = Vector2i.ONE * SLOT_SIZE
	_tile_set.add_source(_atlas_source)
	var anchors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ANCHORS_PATH))
	for key: String in anchors["tiles"]:
		var spec: Variant = anchors["tiles"][key]
		if spec == null:
			continue
		var cell: Vector2i = TileCatalog.TILES[key]["atlas"]
		_atlas_source.create_tile(cell)
		var offset := Vector2i.ONE * ((SLOT_SIZE - TILE_SIZE) >> 1)
		offset.y -= int(spec.get("tiles_above", 0)) * TILE_SIZE
		_atlas_source.get_tile_data(cell, 0).texture_origin = -offset


func refresh_tile(cell: Vector2i) -> void:
	var atlas := _map.get_cell_atlas_coords(1, cell)
	if not _atlas_source.has_tile(atlas) or _map.get_cell_alternative_tile(1, cell) != 0:
		atlas = _map.get_cell_atlas_coords(2, cell)
	if _atlas_source.has_tile(atlas):
		if _tiles.get_cell_atlas_coords(cell) != atlas:
			_tiles.set_cell(cell, 0, atlas)
	elif _tiles.get_cell_source_id(cell) != -1:
		_tiles.erase_cell(cell)


func _refresh(cells: Rect2i) -> void:
	if not cells.has_area():
		_tiles.clear()
		return
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			refresh_tile(Vector2i(x, y))


func place_sprite(id: int, sprite: Node2D, source_path: String, offset := Vector2.ZERO) -> void:
	if not _siblings.has(source_path):
		var path := source_path.get_basename() + "_shadow.png"
		_siblings[source_path] = load(path) as Texture2D
	var silhouette: Sprite2D = _sprites.get(id)
	if silhouette == null:
		silhouette = Sprite2D.new()
		silhouette.centered = false
		_sprites[id] = silhouette
		add_child(silhouette)
	silhouette.texture = _siblings[source_path]
	silhouette.transform = sprite.transform.translated_local(offset)


func erase_sprite(id: int) -> void:
	var sprite: Sprite2D = _sprites.get(id)
	if sprite != null:
		remove_child(sprite)
		sprite.queue_free()
		_sprites.erase(id)
