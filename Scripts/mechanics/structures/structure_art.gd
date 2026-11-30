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
var _foundations: Dictionary[int, Node2D] = {}
var _tower_joins: Dictionary[int, Array] = {}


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
		if joins == _tower_joins.get(id, []):
			continue
		_tower_joins[id] = joins
		if _foundations.has(id):
			_map.remove_child(_foundations[id])
			_foundations[id].queue_free()
			_foundations.erase(id)
		if joins.is_empty():
			continue
		var foundation := Node2D.new()
		foundation.name = "BastionFoundation%d" % id
		foundation.position = _map.map_to_local(origin) - Vector2(8, 8)
		foundation.draw.connect(_draw_foundation.bind(foundation, joins))
		_map.add_child(foundation)
		_foundations[id] = foundation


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
	_tower_joins.erase(id)
	if _foundations.has(id):
		_map.remove_child(_foundations[id])
		_foundations[id].queue_free()
		_foundations.erase(id)


func clear() -> void:
	for id: int in _sprites.keys():
		erase(id)
