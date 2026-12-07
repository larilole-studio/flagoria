extends RefCounted
## Structure elevation sprites. The tilemap retains the gameplay footprint.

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
const TOWER_CAST_LENGTH := 7
const TOWER_FOOT := [
	Vector2(7, 53),
	Vector2(37, 49),
	Vector2(42, 52),
	Vector2(40, 55),
	Vector2(35, 58),
	Vector2(22, 60),
	Vector2(12, 61),
	Vector2(7, 58)
]
const TOWER_DOOR_APPROACH := Rect2i(16, 57, 12, 12)
const TOWER_BLUE := preload("res://art/structures/tower_bastion_blue.png")
const TOWER_RED := preload("res://art/structures/tower_bastion_red.png")
const TOWER_NEUTRAL := preload("res://art/structures/tower_bastion_neutral.png")
const TOWER_MOBS := preload("res://art/structures/tower_bastion_mobs.png")
const GroundCast := preload("res://Scripts/mechanics/structures/ground_cast.gd")

static var _placed_tower_textures: Dictionary[Texture2D, Texture2D] = {}

var _map: TileMap
var _ground_cast: GroundCast
var _sprites: Dictionary[int, Sprite2D] = {}
var _tower_origins: Dictionary[int, Vector2i] = {}
var _castles: Dictionary[int, Sprite2D] = {}
var _production: Dictionary[int, Dictionary] = {}
var _attachments: Dictionary[int, Node2D] = {}
var _wall_joins: Dictionary[int, Array] = {}


func _init(map: TileMap) -> void:
	_map = map
	_ground_cast = GroundCast.new(map)


func attach(id: int, kind: String, top_left: Vector2i, owner: int, turns: int) -> void:
	match kind:
		"castle":
			_attach_castle(id, top_left, owner, turns)
		TOWER, DefenseStats.BALLISTA:
			_attach_tower(id, top_left, owner)
			_sprites[id].modulate = tower_tint(kind)
			set_tower_level(id, 0)
		"mine", "sawmill":
			_remember_production(id, kind == "mine", top_left, turns)


func _remember_production(id: int, mine: bool, top_left: Vector2i, turns: int) -> void:
	var pose := Transform2D(
		FootprintOrientation.angle_rad(turns), MineCart.footprint_position(_map, top_left, turns)
	)
	pose.origin -= pose.basis_xform(MineCart.FOOTPRINT_CENTER)
	var art_shift := Vector2.ZERO
	if not mine:
		# Match the mill animation's offset and pivot on rotated plots.
		art_shift = pose.affine_inverse() * _map.map_to_local(top_left + Vector2i.ONE)
		art_shift -= SawmillAnim.FOOTPRINT_CENTER
	_production[id] = {"pose": pose, "art_shift": art_shift, "mine": mine}


func _attach_castle(id: int, top_left: Vector2i, owner: int, turns: int) -> void:
	var tile := Vector2(_map.tile_set.tile_size)
	var base := _map.map_to_local(top_left) - tile / 2.0 + CASTLE_OFFSETS[turns]
	var angle := FootprintOrientation.angle_rad(turns)
	# Raise the sprite from the footprint's feet. Wall joins keep the plot origin.
	_attach(id, base - CASTLE_ELEVATION.rotated(angle), angle)
	update_owner(id, owner, false)
	_castles[id] = _sprites[id]


func _attach_tower(id: int, top_left: Vector2i, owner: int) -> void:
	# The camera always sees the upright tower. The marker shows the plot's facing.
	_attach(id, tower_position(_map, top_left), 0.0)
	update_owner(id, owner, true)
	_tower_origins[id] = top_left
	_sync_tower_cast(id, [])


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
	set_level_marker(_sprites.get(id), level, Vector2(32, 2))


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
	label.text = "Lv %d" % (level + 1)


func update_owner(id: int, owner: int, is_tower: bool) -> void:
	if not _sprites.has(id):
		return
	if is_tower:
		_sprites[id].texture = _placed_tower_texture(owner)
	else:
		var path := CASTLE_NEUTRAL if owner <= 0 else (CASTLE_BLUE if owner == 1 else CASTLE_RED)
		_sprites[id].texture = load(path) as Texture2D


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


static func _placed_tower_texture(owner: int) -> Texture2D:
	var source := tower_texture(owner)
	if not _placed_tower_textures.has(source):
		var image := source.get_image()
		for y in image.get_height():
			for x in image.get_width():
				# The preview keeps its authored art. Placed towers cast on the map.
				if image.get_pixel(x, y).to_rgba32() == 0x2a223838:
					image.set_pixel(x, y, Color.TRANSPARENT)
		_placed_tower_textures[source] = ImageTexture.create_from_image(image)
	return _placed_tower_textures[source]


static func tower_tint(kind: String) -> Color:
	return Color(0.64, 0.83, 1.0) if kind == DefenseStats.BALLISTA else Color.WHITE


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
					joins.append([offset, step, stone, stone and neighbor.get("gate", false)])
		var at := _map.map_to_local(origin) - Vector2(8, 8)
		if joins != _wall_joins.get(id, []):
			_sync_tower_cast(id, joins)
		_update_joins(id, "BastionFoundation", Transform2D(0.0, at), joins, _draw_foundation)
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
		_update_joins(
			id,
			"ProductionAttachments",
			plot["pose"],
			_production_joins(plot, walls),
			_draw_production_joins,
			-1
		)


func _production_joins(plot: Dictionary, walls: Dictionary) -> Array:
	var joins := []
	var pose: Transform2D = plot["pose"]
	var mine: bool = plot["mine"]
	var feet: Array = MINE_FEET if mine else MILL_FEET
	var shift: Vector2 = plot["art_shift"]
	for side in WallSolver.STEPS.size():
		var step := WallSolver.STEPS[side]
		for index in feet[side].size():
			var offset := Vector2i(index, 0 if step.y < 0 else PRODUCTION_SIZE.y - 1)
			if step.x != 0:
				offset = Vector2i(0 if step.x < 0 else PRODUCTION_SIZE.x - 1, index)
			var center := Vector2(offset * 16) + Vector2(8, 8)
			var neighbor := _map.local_to_map(pose * (center + Vector2(step * 16)))
			var wall: Dictionary = walls.get(neighbor, {})
			var family: String = wall.get("family", "")
			if family != WallSolver.PALISADE and family != WallSolver.STONE:
				continue
			var footing: Vector2 = feet[side][index] + shift
			var apron: bool = wall.get("gate", false) or (step == Vector2i.DOWN and index == 1)
			var reach := 6 if family == WallSolver.STONE else 4
			joins.append([center + Vector2(step * (8 + reach)), footing, step, mine, apron])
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
		_draw_foundation_piece(foundation, join[0], join[1], join[2], join[3])


func _sync_tower_cast(id: int, joins: Array) -> void:
	var sprite_origin := _sprites[id].position
	var plot_origin := sprite_origin + Vector2(0, TOWER_ELEVATION)
	var base := PackedVector2Array()
	for point: Vector2 in TOWER_FOOT:
		base.append(sprite_origin + point)
	var feet: Array[PackedVector2Array] = [base]
	var approach := TOWER_DOOR_APPROACH
	approach.position += Vector2i(sprite_origin)
	var clear: Array[Rect2i] = [approach]
	for join: Array in joins:
		var offset: Vector2i = join[0]
		var step: Vector2i = join[1]
		var gate: bool = join[3]
		if gate:
			var gate_origin := Vector2i(plot_origin) + (offset + step) * _map.tile_set.tile_size
			clear.append(Rect2i(gate_origin, _map.tile_set.tile_size))
			continue
		var shape := _foundation_shape(offset, step, join[2], gate)
		var footing := plot_origin + shape[0]
		var end := plot_origin + shape[1]
		var across := shape[2]
		feet.append(
			PackedVector2Array([footing - across, end - across, end + across, footing + across])
		)
	_ground_cast.set_cast(id, feet, TOWER_CAST_LENGTH, clear)


static func _foundation_shape(
	offset: Vector2i, step: Vector2i, stone: bool, gate: bool
) -> Array[Vector2]:
	# The upright sprite is narrower than its 48 px plot and its stone face
	# starts below the rear wall row. Bring each solved arm into that face.
	var edge := Vector2(offset * 16) + Vector2(8, 8) + Vector2(step * 8)
	var footing := edge - Vector2(step * 8)
	var end := edge + Vector2(step * 2)
	if step.x != 0:
		footing.y = maxf(footing.y, 25.0)
	elif step.y < 0:
		footing.x = clampf(footing.x, 14.0, 34.0)
		footing.y = 27.0
	elif stone:
		# The castle's rear battlements are inset from the footprint edge.
		end.y += 10.0
	if gate:
		end = edge + Vector2(step * 3)
	var width := 8.0 if stone and step.y > 0 else 4.0
	var across := Vector2(0, width) if step.x != 0 else Vector2(width, 0)
	return [footing, end, across]


static func _draw_foundation_piece(
	foundation: Node2D, offset: Vector2i, step: Vector2i, stone: bool, gate: bool
) -> void:
	var shape := _foundation_shape(offset, step, stone, gate)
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
	_ground_cast.erase(id)
	_erase_attachment(id)
	_wall_joins.erase(id)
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
