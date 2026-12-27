class_name WallImpact
extends Node2D

const BAR_SECONDS := 2.5
const BAR_FADE := 0.45
const FLASH_SECONDS := 0.16
const CHIP_SECONDS := 0.36
const WOOD_HIT := preload("res://art/audio/sfx/world/trees/tree_chop_01.wav")
const CRACK := preload("res://art/audio/sfx/world/trees/tree_crack_01.wav")
const STONE_HIT := preload("res://art/audio/sfx/world/sword_hit_mob_02.wav")
const WOOD_CHIP := Color("#d3a66c")
const STONE_CHIP := Color("#c1c9d2")
static var _fracture := PackedVector2Array(
	[
		Vector2(-5, -4),
		Vector2(-2, -2),
		Vector2(-3, 0),
		Vector2(1, 1),
		Vector2(0, 3),
		Vector2(4, 5),
	]
)

var bar_alpha := 0.0
var _age := BAR_SECONDS
var _ratio := 1.0
var _stone := false
var _texture: Texture2D
var _region: Rect2
var _sprite: Rect2
var _chip_directions: Array[Vector2] = []
var _audio: AudioStreamPlayer2D


static func show_hit(map: TileMap, cell: Vector2i, damage: int, left: int) -> void:
	if not map.has_wall(cell) or not map.is_drawn(cell):
		return
	var impact := _ensure(map, cell)
	impact._update_wall(left, map.wall_state(cell)["level"])
	var atlas := map.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
	impact._strike(damage, left, atlas, map.get_cell_atlas_coords(1, cell))
	if left == 0:
		impact.name = "WallBreak%d" % impact.get_instance_id()


static func refresh(map: TileMap, cell: Vector2i, left: int, level: int) -> void:
	var maximum := WallBuilder.max_hp_for_level(level)
	var impact := _at(map, cell)
	if impact == null and left > 0 and left <= maximum * 0.30:
		impact = _ensure(map, cell)
	if impact != null:
		impact._update_wall(left, level)


static func health_bar_alpha(map: TileMap, cell: Vector2i) -> float:
	var impact := _at(map, cell)
	return impact.bar_alpha if impact != null else 0.0


static func forget(map: TileMap, cell: Vector2i) -> void:
	var impact := _at(map, cell)
	if impact != null:
		impact.get_parent().remove_child(impact)
		impact.queue_free()


static func clear(map: TileMap) -> void:
	var effects := map.get_node_or_null("WallImpacts")
	if effects != null:
		map.remove_child(effects)
		effects.queue_free()


static func _at(map: TileMap, cell: Vector2i) -> WallImpact:
	return map.get_node_or_null("WallImpacts/Impact_%d_%d" % [cell.x, cell.y]) as WallImpact


static func _ensure(map: TileMap, cell: Vector2i) -> WallImpact:
	var impact := _at(map, cell)
	if impact != null:
		return impact
	var effects := map.get_node_or_null("WallImpacts")
	if effects == null:
		effects = Node2D.new()
		effects.name = "WallImpacts"
		map.add_child(effects)
	impact = WallImpact.new()
	impact.name = "Impact_%d_%d" % [cell.x, cell.y]
	impact.position = map.map_to_local(cell)
	effects.add_child(impact)
	return impact


func _update_wall(left: int, level: int) -> void:
	var maximum := WallBuilder.max_hp_for_level(level)
	_ratio = float(left) / maximum
	_stone = level >= WallBuilder.STONE_LEVEL
	if left <= 0 or left == maximum:
		bar_alpha = 0.0
	queue_redraw()


func _strike(damage: int, left: int, atlas: TileSetAtlasSource, tile: Vector2i) -> void:
	_age = 0.0
	bar_alpha = 1.0 if left > 0 else 0.0
	_texture = null
	if left > 0 and atlas.has_tile(tile):
		_texture = atlas.texture
		_region = atlas.get_tile_texture_region(tile)
		var origin := Vector2(atlas.get_tile_data(tile, 0).texture_origin)
		_sprite = Rect2(origin - _region.size / 2.0, _region.size)
	_chip_directions.clear()
	for i in 8:
		_chip_directions.append(Vector2(randf_range(-32.0, 32.0), randf_range(-36.0, -17.0)))
	if _audio == null:
		_audio = AudioStreamPlayer2D.new()
		_audio.bus = &"SFX"
		add_child(_audio)
	var heavy := left <= maxi(2, damage * 2)
	_audio.stream = CRACK if heavy else (STONE_HIT if _stone else WOOD_HIT)
	_audio.pitch_scale = (1.25 if _stone else 0.88) * randf_range(0.94, 1.06)
	_audio.volume_db = -8.0 if heavy else -17.0
	_audio.play()
	set_process(true)
	queue_redraw()


func _ready() -> void:
	z_index = 6
	set_process(false)


func _process(delta: float) -> void:
	_age += delta
	if _ratio > 0.0 and _ratio < 1.0:
		bar_alpha = clampf((BAR_SECONDS - _age) / BAR_FADE, 0.0, 1.0)
	queue_redraw()
	if _ratio <= 0.0 and _age >= CHIP_SECONDS and not _audio.playing:
		queue_free()
	elif _age >= BAR_SECONDS:
		set_process(false)


func _draw() -> void:
	var shake := Vector2.ZERO
	if _age < FLASH_SECONDS and _texture != null and _ratio > 0.0:
		var strength := 1.0 - _age / FLASH_SECONDS
		shake.x = sin(_age * 110.0) * strength * 1.4
		var flash := 1.0 + strength * 0.85
		draw_texture_rect_region(
			_texture,
			Rect2(_sprite.position + shake, _sprite.size),
			_region,
			Color(flash, flash, flash)
		)
	if _ratio > 0.0 and _ratio <= 0.30:
		var color := Color("#35303a") if _stone else Color("#4b2824")
		draw_set_transform(shake)
		draw_polyline(_fracture, color, 1.2)
		draw_line(Vector2(-3, 0), Vector2(-6, 3), color, 1.0)
		draw_line(Vector2(1, 1), Vector2(5, -2), color, 1.0)
		draw_set_transform(Vector2.ZERO)
	if _age < CHIP_SECONDS:
		var chip := STONE_CHIP if _stone else WOOD_CHIP
		chip.a = 1.0 - _age / CHIP_SECONDS
		for i in _chip_directions.size():
			var at := Vector2(0, -2) + _chip_directions[i] * _age
			at.y += 95.0 * _age * _age
			draw_rect(Rect2(at, Vector2(2, 1 + i % 2)), chip)
	if bar_alpha > 0.0:
		draw_rect(Rect2(-8, -14, 16, 3), Color(0.11, 0.09, 0.10, bar_alpha))
		var fill := Color("#e5c157") if _ratio > 0.30 else Color("#fd7859")
		fill.a = bar_alpha
		draw_rect(Rect2(-7, -13, 14.0 * _ratio, 1), fill)
