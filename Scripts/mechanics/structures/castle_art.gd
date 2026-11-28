extends RefCounted
## Castle elevation sprites. Collision and the live flags stay in the tilemap.

const BLUE := "res://art/structures/castle_a_blue.png"
const RED := "res://art/structures/castle_a_red.png"
const NEUTRAL := "res://art/structures/castle_a_neutral.png"
const TURN_OFFSETS := [Vector2.ZERO, Vector2(0, 112), Vector2(112, 80), Vector2(80, 0)]

var _map: TileMap
var _sprites: Dictionary[int, Sprite2D] = {}


func _init(map: TileMap) -> void:
	_map = map


func attach(id: int, top_left: Vector2i, owner: int, turns: int) -> void:
	var sprite := Sprite2D.new()
	sprite.centered = false
	var tile := Vector2(_map.tile_set.tile_size)
	# The structure grid rotates its art around the plot's top-left.
	sprite.position = _map.map_to_local(top_left) - tile / 2.0 + TURN_OFFSETS[turns]
	sprite.rotation = -float(turns) * PI / 2.0
	sprite.z_index = _map.get_layer_z_index(1)
	_map.add_child(sprite)
	_sprites[id] = sprite
	update_owner(id, owner)


func has_sprite(id: int) -> bool:
	return _sprites.has(id)


func update_owner(id: int, owner: int) -> void:
	if _sprites.has(id):
		var path := NEUTRAL if owner <= 0 else (BLUE if owner == 1 else RED)
		_sprites[id].texture = load(path) as Texture2D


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
