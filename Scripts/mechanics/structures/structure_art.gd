extends RefCounted
## Structure elevation sprites. The tilemap retains the gameplay footprint.

const CastleCasts := preload("res://Scripts/mechanics/structures/castle_casts.gd")
const CASTLE_BLUE := "res://art/structures/castle_a_blue.png"
const CASTLE_RED := "res://art/structures/castle_a_red.png"
const CASTLE_NEUTRAL := "res://art/structures/castle_a_neutral.png"
const CASTLE_ELEVATION := Vector2(0, 48)
const CASTLE_OFFSETS: Array[Vector2] = [
	Vector2.ZERO, Vector2(0, 112), Vector2(112, 80), Vector2(80, 0)
]

const ProductionCasts := preload("res://Scripts/mechanics/structures/production_casts.gd")
const PRODUCTION_SIZE := Vector2i(3, 2)
# The mine's northeast plot cell has no backing tile. Its north and east
# edges both lead diagonally to the boulder instead of ending in grass.
const MINE_FEET := [
	[Vector2(8, 11), Vector2(24, 8), Vector2(32, 12)],
	[Vector2(32, 12), Vector2(31, 24)],
	[Vector2(13, 22), Vector2(24, 27), Vector2(32, 26)],
	[Vector2(9, 12), Vector2(12, 23)],
]
const MILL_FEET := [
	[Vector2(13, 8), Vector2(24, 5), Vector2(36, 8)],
	[Vector2(35, 9), Vector2(42, 24)],
	[Vector2(9, 26), Vector2(24, 25), Vector2(38, 26)],
	[Vector2(10, 10), Vector2(9, 24)],
]

const DefenseCasts := preload("res://Scripts/mechanics/structures/defense_casts.gd")
const TOWER := DefenseStats.WOOD
const TOWER_ELEVATION := DefenseCasts.ELEVATION
const TOWER_BLUE := preload("res://art/structures/tower_bastion_blue.png")
const TOWER_RED := preload("res://art/structures/tower_bastion_red.png")
const TOWER_NEUTRAL := preload("res://art/structures/tower_bastion_neutral.png")
const TOWER_MOBS := preload("res://art/structures/tower_bastion_mobs.png")

const MINE_BADGE := Vector2(6, 7)
const MILL_BADGE := Vector2(11, 12)
const TOWER_BADGE := Vector2(17, 34)
const BADGE_ROWS := [
	".IIIIIIII.",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILLLLIDDDI",
	"ILLLI.IDDI",
	"ILII...IDI",
	".I......I.",
]

static var _badge_textures: Dictionary[bool, Texture2D] = {}

var _map: TileMap
var _defense_casts: DefenseCasts
var _sprites: Dictionary[int, Sprite2D] = {}
var _tower_origins: Dictionary[int, Vector2i] = {}
var _castle_casts: CastleCasts
var _castle_turns: Dictionary[int, int] = {}
var _castles: Dictionary[int, Sprite2D] = {}
var _production_casts: ProductionCasts
var _production: Dictionary[int, Dictionary] = {}
var _attachments: Dictionary[int, Node2D] = {}
var _wall_joins: Dictionary[int, Array] = {}


func _init(map: TileMap) -> void:
	_map = map


func attach(id: int, kind: String, top_left: Vector2i, owner: int, turns: int) -> void:
	match kind:
		"castle":
			_attach_castle(id, top_left, owner, turns)
		TOWER:
			_attach_tower(id, top_left)
			update_owner(id, owner, kind)
			set_tower_level(id, 0)
		"mine", "sawmill":
			_remember_production(id, kind == "mine", top_left, turns)


func _remember_production(id: int, mine: bool, top_left: Vector2i, turns: int) -> void:
	if _production_casts == null:
		_production_casts = ProductionCasts.new(_map, MINE_FEET, MILL_FEET, PRODUCTION_SIZE)
		_map.add_child(_production_casts)
	var plot := ProductionCasts.layout(_map, top_left, mine, turns)
	_production[id] = plot
	_production_casts.place_production(id, plot, [])


func _attach_castle(id: int, top_left: Vector2i, owner: int, turns: int) -> void:
	_attach(id, castle_position(_map, top_left, turns), FootprintOrientation.angle_rad(turns))
	update_owner(id, owner, "castle")
	_castles[id] = _sprites[id]
	_castle_turns[id] = turns
	if _castle_casts == null:
		_castle_casts = CastleCasts.new(_map, CASTLE_ELEVATION)
		_map.add_child(_castle_casts)
	_castle_casts.place_castle(id, Vector2i(_castles[id].position.round()), turns, [])


func _attach_tower(id: int, top_left: Vector2i) -> void:
	# The camera always sees the upright tower. The marker shows the plot's facing.
	_attach(id, tower_position(_map, top_left), 0.0)
	_tower_origins[id] = top_left
	if _defense_casts == null:
		_defense_casts = DefenseCasts.new(_map)
		_map.add_child(_defense_casts)
	_defense_casts.place_defense(id, top_left, Vector2i(_sprites[id].position), [])


func _attach(id: int, at: Vector2, angle: float) -> void:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.position = at
	sprite.rotation = angle
	sprite.z_index = _map.get_layer_z_index(1)
	_map.add_child(sprite)
	_sprites[id] = sprite


func has_castle(id: int) -> bool:
	return _castles.has(id)


func has_sprite(id: int) -> bool:
	return _sprites.has(id)


func set_tower_level(id: int, level: int) -> void:
	var sprite: Sprite2D = _sprites.get(id)
	if sprite != null:
		sprite.self_modulate = tower_tint(level)
		set_level_marker(sprite, level, Vector2(32, 2))


func set_level_marker(sprite: Node2D, level: int, offset := Vector2(-10, -22)) -> void:
	if sprite == null:
		return
	var label := sprite.get_node_or_null("LevelMarker") as Label
	if label == null:
		label = Label.new()
		label.name = "LevelMarker"
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.position = offset
		label.rotation = -sprite.rotation
		label.z_index = 2
		label.add_theme_font_size_override("font_size", 10)
		label.add_theme_constant_override("outline_size", 3)
		sprite.add_child(label)
	label.modulate = sprite.self_modulate
	label.text = "Lv %d" % (level + 1)


func attach_production(id: int, kind: String, owner: int, sprite: AnimatedSprite2D) -> void:
	set_level_marker(sprite, 0)
	_update_badge(id, kind, owner, sprite)


func _update_badge(id: int, kind: String, owner: int, production: AnimatedSprite2D) -> void:
	var sprite: Node2D
	var mount: Vector2
	if production != null:
		sprite = production
		mount = production.offset + (MINE_BADGE if kind == "mine" else MILL_BADGE)
	elif kind == TOWER:
		sprite = _sprites.get(id)
		mount = TOWER_BADGE
	else:
		return
	var badge := sprite.get_node_or_null("TeamClothBadge") as Sprite2D
	if owner <= 0:
		if badge != null:
			badge.hide()
		return
	if badge == null:
		badge = Sprite2D.new()
		badge.name = "TeamClothBadge"
		badge.centered = false
		badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		badge.position = mount
		sprite.add_child(badge)
	badge.texture = _badge_texture(owner == 1)
	badge.show()


static func _badge_texture(blue: bool) -> Texture2D:
	if not _badge_textures.has(blue):
		var palette := {
			"I": Color("#2a2238"),
			"L": Color("#3b6fe0") if blue else Color("#e04a4a"),
			"D": Color("#26439a") if blue else Color("#992e3e"),
		}
		var image := Image.create_empty(10, BADGE_ROWS.size(), false, Image.FORMAT_RGBA8)
		for y in BADGE_ROWS.size():
			var row: String = BADGE_ROWS[y]
			for x in row.length():
				if row[x] in palette:
					image.set_pixel(x, y, palette[row[x]])
		_badge_textures[blue] = ImageTexture.create_from_image(image)
	return _badge_textures[blue]


func update_owner(id: int, owner: int, kind: String, production: AnimatedSprite2D = null) -> void:
	_update_badge(id, kind, owner, production)
	if not _sprites.has(id):
		return
	if DefenseStats.TYPES.has(kind):
		_sprites[id].texture = DefenseCasts.placed_texture(tower_texture(owner))
	else:
		_sprites[id].texture = castle_texture(owner)


static func castle_texture(owner: int) -> Texture2D:
	var path := CASTLE_NEUTRAL if owner <= 0 else (CASTLE_BLUE if owner == 1 else CASTLE_RED)
	return load(path) as Texture2D


static func castle_position(map: TileMap, top_left: Vector2i, turns: int = 0) -> Vector2:
	var tile := Vector2(map.tile_set.tile_size)
	var base := map.map_to_local(top_left) - tile / 2.0 + CASTLE_OFFSETS[turns]
	# Raise the sprite from the footprint's feet. Wall joins keep the plot origin.
	return base - CASTLE_ELEVATION.rotated(FootprintOrientation.angle_rad(turns))


static func tower_texture(owner: int) -> Texture2D:
	match owner:
		1:
			return TOWER_BLUE
		0:
			return TOWER_NEUTRAL
		-1:
			return TOWER_MOBS
		_:
			return TOWER_RED


static func tower_tint(level: int) -> Color:
	return Color(0.64, 0.83, 1.0) if level == DefenseStats.BALLISTA_LEVEL else Color.WHITE


static func tower_position(map: TileMap, top_left: Vector2i) -> Vector2:
	var tile := Vector2(map.tile_set.tile_size)
	return map.map_to_local(top_left) - tile / 2.0 - Vector2(0, TOWER_ELEVATION)


func sync_wall_joins(walls: Dictionary) -> void:
	for id: int in _tower_origins:
		var origin := _tower_origins[id]
		var joins := []
		for offset: Vector2i in WallSolver.RING_AT:
			for side: String in WallSolver.RING_ARMS[WallSolver.RING_AT[offset]]:
				var step := WallSolver.STEPS["NESW".find(side)]
				var neighbor: Dictionary = walls.get(origin + offset + step, {})
				if not neighbor.is_empty():
					var stone: bool = neighbor["family"] == WallSolver.STONE
					joins.append([offset, step, stone, neighbor.get("gate", false)])
		var at := _map.map_to_local(origin) - Vector2(8, 8)
		if joins != _wall_joins.get(id, []):
			_defense_casts.place_defense(id, origin, Vector2i(_sprites[id].position), joins)
		_update_joins(id, "BastionFoundation", Transform2D(0.0, at), joins, _draw_foundation)
	for id: int in _castles:
		var castle_transform := _castles[id].transform.translated_local(CASTLE_ELEVATION)
		var joins := _castle_joins(castle_transform, walls)
		if joins != _wall_joins.get(id, []):
			_castle_casts.place_castle(
				id, Vector2i(_castles[id].position.round()), _castle_turns[id], joins
			)
		_update_joins(
			id,
			"CastleAttachments",
			castle_transform,
			joins,
			_draw_castle_joins,
			_map.get_layer_z_index(1)
		)

	for id: int in _production:
		var plot: Dictionary = _production[id]
		var joins := _production_joins(plot, walls)
		if joins != _wall_joins.get(id, []):
			_production_casts.place_production(id, plot, joins)
		_update_joins(id, "ProductionAttachments", plot["pose"], joins, _draw_production_joins, -1)


func _production_joins(plot: Dictionary, walls: Dictionary) -> Array:
	var joins := []
	var pose: Transform2D = plot["pose"]
	var mine: bool = plot["mine"]
	var feet: Array = MINE_FEET if mine else MILL_FEET
	var shift: Vector2 = plot["art_shift"]
	for side in WallSolver.STEPS.size():
		var step := WallSolver.STEPS[side]
		for index in feet[side].size():
			var offset := ProductionCasts.join_cell(step, index, PRODUCTION_SIZE)
			var center := Vector2(offset * 16) + Vector2(8, 8)
			var neighbor := _map.local_to_map(pose * (center + Vector2(step * 16)))
			var wall: Dictionary = walls.get(neighbor, {})
			var family: String = wall.get("family", "")
			if family != WallSolver.PALISADE and family != WallSolver.STONE:
				continue
			var footing: Vector2 = feet[side][index] + shift
			var apron: bool = wall.get("gate", false) or (step == Vector2i.DOWN and index == 1)
			var reach := 6 if family == WallSolver.STONE else 4
			joins.append(
				[
					center + Vector2(step * (8 + reach)),
					footing,
					step,
					mine,
					apron,
					side,
					index,
					reach,
					neighbor
				]
			)
	return joins


static func _draw_production_joins(attachment: Node2D, joins: Array) -> void:
	for join: Array in joins:
		var end: Vector2 = join[0]
		var footing: Vector2 = join[1]
		var step: Vector2i = join[2]
		var mine: bool = join[3]
		var apron: bool = join[4]
		var across := Vector2(-step.y, step.x) * (6.0 if apron else 3.0)
		var outline := Color("#393747") if mine else Color("#49342c")
		var face := Color("#858da0") if mine else Color("#a36b41")
		var cap := Color("#b7b9c6") if mine else Color("#d6a369")
		_draw_attachment_face(
			attachment, footing - across, end - across, end + across, footing + across, outline
		)
		var inset := across * (0.83 if apron else 0.67)
		_draw_attachment_face(
			attachment, footing - inset, end - inset, end + inset, footing + inset, face
		)
		_draw_attachment_face(attachment, footing - inset, end - inset, end, footing, cap)


func _castle_joins(plot: Transform2D, walls: Dictionary) -> Array:
	var joins := []
	# Use the same local axes as the sprite so saved rotations follow the plot.
	for column in 7:
		var center := Vector2(column * 16 + 8, 8)
		if _wall_family_at(plot * (center + Vector2(0, -16)), walls) == WallSolver.PALISADE:
			joins.append([center, Vector2.UP])
	if _wall_family_at(plot * Vector2(-8, 8), walls) == WallSolver.PALISADE:
		joins.append([Vector2(8, 8), Vector2.LEFT])
	for row in 5:
		var center := Vector2(104, row * 16 + 8)
		var cell := _map.local_to_map(plot * (center + Vector2(16, 0)))
		var wall: Dictionary = walls.get(cell, {})
		if wall.get("family") == WallSolver.STONE and not wall.get("gate", false):
			joins.append([center, Vector2.RIGHT])
	return joins


func _wall_family_at(point: Vector2, walls: Dictionary) -> String:
	var wall: Dictionary = walls.get(_map.local_to_map(point), {})
	return wall.get("family", "")


func _update_joins(
	id: int, node_name: String, pose: Transform2D, joins: Array, draw_joins: Callable, z := 0
) -> void:
	if joins == _wall_joins.get(id, []):
		return
	_wall_joins[id] = joins
	_erase_attachment(id)
	if joins.is_empty():
		return
	var attachment := Node2D.new()
	attachment.name = "%s%d" % [node_name, id]
	attachment.transform = pose
	attachment.z_index = z
	attachment.draw.connect(draw_joins.bind(attachment, joins))
	_map.add_child(attachment)
	if _sprites.has(id):
		_map.move_child(attachment, _sprites[id].get_index())
	_attachments[id] = attachment


static func _draw_castle_joins(attachment: Node2D, joins: Array) -> void:
	for join: Array in joins:
		var center: Vector2 = join[0]
		match join[1]:
			Vector2.UP:
				var at := Vector2(center.x - 5, -2)
				attachment.draw_rect(Rect2(at, Vector2(10, 20)), Color("#363b50"))
				attachment.draw_rect(Rect2(at + Vector2(1, 0), Vector2(8, 20)), Color("#7c8497"))
				for y in [4, 10]:
					attachment.draw_rect(Rect2(at + Vector2(1, y), Vector2(8, 1)), Color("#565e72"))
			Vector2.LEFT:
				_draw_attachment_face(
					attachment,
					Vector2(-2, 6),
					Vector2(9, 11),
					Vector2(9, 23),
					Vector2(-2, 13),
					Color("#363b50")
				)
				_draw_attachment_face(
					attachment,
					Vector2(-2, 7),
					Vector2(9, 12),
					Vector2(9, 20),
					Vector2(-2, 11),
					Color("#8c95a6")
				)
			Vector2.RIGHT:
				var at := center + Vector2(6, -5)
				attachment.draw_rect(Rect2(at, Vector2(10, 11)), Color("#363b50"))
				attachment.draw_rect(Rect2(at + Vector2(0, 1), Vector2(10, 7)), Color("#8991a3"))
				attachment.draw_rect(Rect2(at + Vector2(0, 2), Vector2(10, 2)), Color("#adafbb"))


static func _draw_foundation(foundation: Node2D, joins: Array) -> void:
	for join: Array in joins:
		_draw_foundation_piece(foundation, join[0], join[1], join[2], join[2] and join[3])


static func _draw_foundation_piece(
	foundation: Node2D, offset: Vector2i, step: Vector2i, stone: bool, gate: bool
) -> void:
	var shape := DefenseCasts.foundation_shape(offset, step, stone, gate)
	var footing := shape[0]
	var end := shape[1]
	var across := shape[2]
	var face := Vector2(0, 2) if step.x != 0 else Vector2(1, 0)
	_draw_attachment_face(
		foundation,
		footing - across,
		end - across,
		end + across + face,
		footing + across + face,
		Color("#363b50")
	)
	_draw_attachment_face(
		foundation,
		footing - across + face,
		end - across + face,
		end + across,
		footing + across,
		Color("#a4a7b3")
	)
	_draw_attachment_face(
		foundation, footing, end, end + across, footing + across, Color("#737b90")
	)
	if stone and step.y > 0:
		for y in range(int(footing.y) + 4, int(end.y), 5):
			var seam := Vector2(footing.x, y)
			_draw_attachment_face(
				foundation,
				seam - across + face,
				seam + across,
				seam + across + Vector2.DOWN,
				seam - across + face + Vector2.DOWN,
				Color("#525970")
			)


static func _draw_attachment_face(
	foundation: Node2D, a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color
) -> void:
	foundation.draw_colored_polygon(PackedVector2Array([a, b, c, d]), color)


func erase(id: int) -> void:
	if _tower_origins.has(id):
		_defense_casts.erase(id)
	_erase_attachment(id)
	_wall_joins.erase(id)
	if _production.erase(id):
		_production_casts.erase(id)
	_tower_origins.erase(id)
	if _castles.erase(id):
		_castle_casts.erase(id)
		_castle_turns.erase(id)
	if _sprites.has(id):
		var sprite := _sprites[id]
		_map.remove_child(sprite)
		sprite.queue_free()
		_sprites.erase(id)


func _erase_attachment(id: int) -> void:
	if _attachments.has(id):
		_map.remove_child(_attachments[id])
		_attachments[id].queue_free()
		_attachments.erase(id)


func clear() -> void:
	for id: int in _sprites.keys():
		erase(id)
	for id: int in _production.keys():
		erase(id)
