extends RefCounted
## Structure elevation sprites. The tilemap retains the gameplay footprint.

const CASTLE_BLUE := "res://art/structures/castle_a_blue.png"
const CASTLE_RED := "res://art/structures/castle_a_red.png"
const CASTLE_NEUTRAL := "res://art/structures/castle_a_neutral.png"
const CASTLE_OFFSETS: Array[Vector2] = [
	Vector2.ZERO, Vector2(0, 112), Vector2(112, 80), Vector2(80, 0)
]

const TOWER := "tower_wood"
const TOWER_ELEVATION := 16.0
const TOWER_BLUE := preload("res://art/structures/tower_bastion_blue.png")
const TOWER_RED := preload("res://art/structures/tower_bastion_red.png")
const TOWER_NEUTRAL := preload("res://art/structures/tower_bastion_neutral.png")
const TOWER_MOBS := preload("res://art/structures/tower_bastion_mobs.png")

var _map: TileMap
var _sprites: Dictionary[int, Sprite2D] = {}
var _tower_origins: Dictionary[int, Vector2i] = {}
var _castles: Dictionary[int, Sprite2D] = {}
var _attachments: Dictionary[int, Node2D] = {}
var _wall_joins: Dictionary[int, Array] = {}


func _init(map: TileMap) -> void:
	_map = map


func attach(id: int, kind: String, top_left: Vector2i, owner: int, turns: int) -> void:
	match kind:
		"castle":
			_attach_castle(id, top_left, owner, turns)
		TOWER:
			_attach_tower(id, top_left, owner)


func _attach_castle(id: int, top_left: Vector2i, owner: int, turns: int) -> void:
	var tile := Vector2(_map.tile_set.tile_size)
	var at := _map.map_to_local(top_left) - tile / 2.0 + CASTLE_OFFSETS[turns]
	# The castle rotates with its plot.
	_attach(id, at, -float(turns) * PI / 2.0)
	update_owner(id, owner, false)
	_castles[id] = _sprites[id]


func _attach_tower(id: int, top_left: Vector2i, owner: int) -> void:
	# The camera always sees the upright tower. The marker shows the plot's facing.
	_attach(id, tower_position(_map, top_left), 0.0)
	update_owner(id, owner, true)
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


func update_owner(id: int, owner: int, is_tower: bool) -> void:
	if not _sprites.has(id):
		return
	if is_tower:
		_sprites[id].texture = tower_texture(owner)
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
		_update_joins(id, "BastionFoundation", Transform2D(0.0, at), joins, _draw_foundation)
	for id: int in _castles:
		var castle_transform := _castles[id].transform
		var joins := _castle_joins(castle_transform, walls)
		_update_joins(
			id,
			"CastleAttachments",
			castle_transform,
			joins,
			_draw_castle_joins,
			_map.get_layer_z_index(1)
		)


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
				_add_masonry(
					attachment,
					Vector2(-2, 6),
					Vector2(9, 11),
					Vector2(9, 23),
					Vector2(-2, 13),
					Color("#363b50")
				)
				_add_masonry(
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


static func _draw_foundation_piece(
	foundation: Node2D, offset: Vector2i, step: Vector2i, stone: bool, gate: bool
) -> void:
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
	var face := Vector2(0, 2) if step.x != 0 else Vector2(1, 0)
	_add_masonry(
		foundation,
		footing - across,
		end - across,
		end + across + face,
		footing + across + face,
		Color("#363b50")
	)
	_add_masonry(
		foundation,
		footing - across + face,
		end - across + face,
		end + across,
		footing + across,
		Color("#a4a7b3")
	)
	_add_masonry(foundation, footing, end, end + across, footing + across, Color("#737b90"))
	if stone and step.y > 0:
		for y in range(int(footing.y) + 4, int(end.y), 5):
			var seam := Vector2(footing.x, y)
			_add_masonry(
				foundation,
				seam - across + face,
				seam + across,
				seam + across + Vector2.DOWN,
				seam - across + face + Vector2.DOWN,
				Color("#525970")
			)


static func _add_masonry(
	foundation: Node2D, a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color
) -> void:
	foundation.draw_colored_polygon(PackedVector2Array([a, b, c, d]), color)


func erase(id: int) -> void:
	if not _sprites.has(id):
		return
	var sprite := _sprites[id]
	_map.remove_child(sprite)
	sprite.queue_free()
	_sprites.erase(id)
	_tower_origins.erase(id)
	_castles.erase(id)
	_wall_joins.erase(id)
	_erase_attachment(id)


func _erase_attachment(id: int) -> void:
	if _attachments.has(id):
		_map.remove_child(_attachments[id])
		_attachments[id].queue_free()
		_attachments.erase(id)


func clear() -> void:
	for id: int in _sprites.keys():
		erase(id)
