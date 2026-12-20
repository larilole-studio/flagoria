extends RefCounted
## Structure elevation sprites. The tilemap retains the gameplay footprint.

const AttachmentLayout := preload(
	"res://Scripts/mechanics/structures/structure_attachment_layout.gd"
)

const CASTLE_BLUE := "res://art/structures/castle_a_blue.png"
const CASTLE_RED := "res://art/structures/castle_a_red.png"
const CASTLE_NEUTRAL := "res://art/structures/castle_a_neutral.png"
const CASTLE_ELEVATION := Vector2(0, 48)
const CASTLE_OFFSETS: Array[Vector2] = [
	Vector2.ZERO, Vector2(0, 112), Vector2(112, 80), Vector2(80, 0)
]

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

const TOWER := DefenseStats.WOOD
const TOWER_ELEVATION := 16.0
const TOWER_BLUE := preload("res://art/structures/tower_blue.png")
const TOWER_RED := preload("res://art/structures/tower_red.png")
const TOWER_NEUTRAL := preload("res://art/structures/tower_neutral.png")
const TOWER_MOBS := preload("res://art/structures/tower_mobs.png")

const CLOTH_SHADER := preload("res://art/structures/owner_cloth.gdshader")
const CASTLE_EMBLEM := Vector2(60, 73)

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
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILI...IDDI",
	".I......I.",
]

static var _badge_textures: Dictionary[String, Texture2D] = {}
static var _cloth_materials: Dictionary[String, ShaderMaterial] = {}


class ClothEmblem:
	extends Node2D
	var mask: int
	var ink: Color

	func _draw() -> void:
		for y in PlayerAppearance.GRID_SIZE:
			for x in PlayerAppearance.GRID_SIZE:
				if mask & (1 << (y * PlayerAppearance.GRID_SIZE + x)):
					draw_rect(Rect2(x, y, 1, 1), ink)


var _map: TileMap
var _sprites: Dictionary[int, Sprite2D] = {}
var _tower_origins: Dictionary[int, Vector2i] = {}
var _castles: Dictionary[int, Sprite2D] = {}
var _production: Dictionary[int, Dictionary] = {}
var _attachments: Dictionary[int, Node2D] = {}
var _wall_joins: Dictionary[int, Array] = {}
var _presentations: Dictionary[int, Array] = {}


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
	_production[id] = AttachmentLayout.production_layout(_map, top_left, mine, turns)


func _attach_castle(id: int, top_left: Vector2i, owner: int, turns: int) -> void:
	_attach(id, castle_position(_map, top_left, turns), FootprintOrientation.angle_rad(turns))
	update_owner(id, owner, "castle")
	_castles[id] = _sprites[id]


func _attach_tower(id: int, top_left: Vector2i) -> void:
	# The camera always sees the upright tower. The marker shows the plot's facing.
	_attach(id, tower_position(_map, top_left), 0.0)
	_tower_origins[id] = top_left


func _attach(id: int, at: Vector2, angle: float) -> void:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.position = at
	sprite.rotation = angle
	sprite.z_index = _map.get_layer_z_index(1)
	_map.add_child(sprite)
	_sprites[id] = sprite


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
	var source := MineCart.SHEET if kind == "mine" else SawmillAnim.SHEET
	var shadows := GroundShadows.for_map(_map)
	if shadows != null:
		shadows.place_sprite(id, sprite, source.resource_path, sprite.offset)
	update_owner(id, owner, kind, sprite)


func _update_badge(kind: String, appearance: Dictionary, sprite: Node2D, mount: Vector2) -> void:
	var badge := sprite.get_node_or_null("TeamClothBadge") as Sprite2D
	if appearance.is_empty():
		if badge != null:
			badge.hide()
		var emblem := sprite.get_node_or_null("OwnerEmblem") as ClothEmblem
		if emblem != null:
			emblem.hide()
		return
	if kind == "castle":
		_update_emblem(sprite, CASTLE_EMBLEM, appearance)
		return
	if badge == null:
		badge = Sprite2D.new()
		badge.name = "TeamClothBadge"
		badge.centered = false
		badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		badge.position = mount
		sprite.add_child(badge)
	badge.texture = _badge_texture(appearance["color"])
	badge.show()
	_update_emblem(badge, Vector2.ONE, appearance)


static func _update_emblem(parent: Node2D, at: Vector2, appearance: Dictionary) -> void:
	var emblem := parent.get_node_or_null("OwnerEmblem") as ClothEmblem
	var mask := PlayerAppearance.emblem_mask(appearance["emblem"])
	if mask <= 0:
		if emblem != null:
			emblem.hide()
		return
	if emblem == null:
		emblem = ClothEmblem.new()
		emblem.name = "OwnerEmblem"
		emblem.position = at
		parent.add_child(emblem)
	emblem.mask = mask
	var ramp := PlayerAppearance.cloth(appearance["color"])
	var base: Color = ramp[1]
	emblem.ink = (
		Color("#252031") if base.srgb_to_linear().get_luminance() > 0.30 else Color("#fff5db")
	)
	emblem.show()
	emblem.queue_redraw()


static func _badge_texture(color: String) -> Texture2D:
	if not _badge_textures.has(color):
		var ramp := PlayerAppearance.cloth(color)
		var palette := {"I": Color("#2a2238"), "L": ramp[1], "D": ramp[0]}
		var image := Image.create_empty(10, BADGE_ROWS.size(), false, Image.FORMAT_RGBA8)
		for y in BADGE_ROWS.size():
			var row: String = BADGE_ROWS[y]
			for x in row.length():
				if row[x] in palette:
					image.set_pixel(x, y, palette[row[x]])
		_badge_textures[color] = ImageTexture.create_from_image(image)
	return _badge_textures[color]


static func _cloth_material(color: String) -> ShaderMaterial:
	if color in ["blue", "red", ""]:
		return null
	if not _cloth_materials.has(color):
		var ramp := PlayerAppearance.cloth(color)
		var material := ShaderMaterial.new()
		material.shader = CLOTH_SHADER
		material.set_shader_parameter("cloth_dark", ramp[0])
		material.set_shader_parameter("cloth_base", ramp[1])
		_cloth_materials[color] = material
	return _cloth_materials[color]


func update_owner(id: int, owner: int, kind: String, production: AnimatedSprite2D = null) -> void:
	if not _sprites.has(id) and production == null:
		return
	var sessions := PlayerAppearance.sessions_for(_map)
	if sessions != null and not sessions.appearances_changed.is_connected(_refresh_appearances):
		sessions.appearances_changed.connect(_refresh_appearances)
	_presentations[id] = [owner, kind, production]
	_apply_appearance(id, owner, kind, production)


func _refresh_appearances() -> void:
	for id in _presentations:
		var placement := _presentations[id]
		_apply_appearance(id, placement[0], placement[1], placement[2])


func _apply_appearance(id: int, owner: int, kind: String, production: AnimatedSprite2D) -> void:
	var appearance := PlayerAppearance.for_node(_map, owner)
	if production != null:
		var mount := production.offset + (MINE_BADGE if kind == "mine" else MILL_BADGE)
		_update_badge(kind, appearance, production, mount)
		return
	var sprite := _sprites[id]
	_update_badge(kind, appearance, sprite, TOWER_BADGE)
	var color: String = appearance.get("color", "")
	var art_owner := owner if owner <= 0 else (2 if color == "red" else 1)
	var texture := (
		tower_texture(art_owner) if DefenseStats.TYPES.has(kind) else castle_texture(art_owner)
	)
	sprite.material = _cloth_material(color)
	if sprite.texture == texture:
		return
	sprite.texture = texture
	var shadows := GroundShadows.for_map(_map)
	if shadows != null:
		shadows.place_sprite(id, sprite, texture.resource_path)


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
		_update_joins(id, "TowerFoundation", Transform2D(0.0, at), joins, _draw_foundation)
	for id: int in _castles:
		var castle_transform := _castles[id].transform.translated_local(CASTLE_ELEVATION)
		var joins := _castle_joins(castle_transform, walls)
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
			var offset := AttachmentLayout.join_cell(step, index, PRODUCTION_SIZE)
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
	var shape := AttachmentLayout.foundation_shape(offset, step, stone, gate)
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
	var shadows := GroundShadows.for_map(_map)
	if shadows != null:
		shadows.erase_sprite(id)
	_erase_attachment(id)
	_wall_joins.erase(id)
	_presentations.erase(id)
	_production.erase(id)
	_tower_origins.erase(id)
	_castles.erase(id)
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
