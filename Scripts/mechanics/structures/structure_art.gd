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


func erase(id: int) -> void:
	if not _sprites.has(id):
		return
	var sprite := _sprites[id]
	_map.remove_child(sprite)
	sprite.queue_free()
	_sprites.erase(id)


func clear() -> void:
	for id: int in _sprites.keys():
		erase(id)
