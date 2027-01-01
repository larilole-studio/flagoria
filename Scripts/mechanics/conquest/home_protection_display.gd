extends Node2D

const SHIELD := preload("res://art/mobs/armour_pickup.png")
const NEAR_TILES_SQUARED := 16
const SHIELD_OFFSET := Vector2(16, -24)
const PERIMETER_COLOR := Color(0.59, 0.88, 1.0, 0.52)

var _castle_ids: Array[int]
var _markers: Dictionary[int, Node2D] = {}
var _outline: PackedVector2Array
var _selected := 0

@onready var _map: TileMap = $"../../worldMap"
@onready var _sieges: SiegeWindows = $"../../SiegeWindows"
@onready var _interaction: Interaction = $"../../Interaction"
@onready var _upgrades: ProductionUpgrades = $"../../ProductionUpgrades"
@onready var _land: LandScore = $"../../LandScore"


func _init(castle_ids: Array[int]) -> void:
	_castle_ids = castle_ids
	name = "HomeProtection"


func _ready() -> void:
	_outline = _perimeter_outline(_map.tile_set.tile_size)
	_land.defense_tapped.connect(_select_home)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventScreenTouch or event.pressed or event.canceled:
		return
	if not is_instance_valid(_interaction.player) or _interaction.touch_on_hud(event.position):
		return
	if _interaction.build.tracks_pointer():
		return
	_selected = 0


func _select_home(entry: Dictionary) -> void:
	_selected = entry.get("id", 0) if SiegeWindows.is_home(entry) else 0


func _process(_delta: float) -> void:
	var player := _interaction.player
	if not is_instance_valid(player) or Interaction.player_dead(player):
		_selected = 0
		hide()
		return
	show()
	var player_cell := _map.local_to_map(_map.to_local(player.global_position))
	for id in _castle_ids:
		var entry := _upgrades.placement(id)
		if not _sieges.home_protected(entry) or not _map.is_drawn(entry["anchor"]):
			_remove_marker(id)
			continue
		var anchor: Vector2i = entry["anchor"]
		var marker: Node2D = _markers.get(id)
		if marker == null:
			marker = _add_marker(id)
		marker.global_position = _map.to_global(_map.map_to_local(anchor))
		marker.get_node("Perimeter").visible = (
			id == _selected or Vector2(player_cell - anchor).length_squared() <= NEAR_TILES_SQUARED
		)
	if _selected != 0 and _selected not in _castle_ids:
		_selected = 0
	for id in _markers.keys():
		if id not in _castle_ids:
			_remove_marker(id)


func _remove_marker(id: int) -> void:
	if _markers.has(id):
		var marker := _markers[id]
		remove_child(marker)
		marker.queue_free()
		_markers.erase(id)


func _add_marker(id: int) -> Node2D:
	var marker := Node2D.new()
	marker.name = str(id)
	var shield := Sprite2D.new()
	shield.name = "Shield"
	shield.texture = SHIELD
	shield.texture_filter = TEXTURE_FILTER_NEAREST
	shield.position = SHIELD_OFFSET
	shield.scale = Vector2.ONE * 1.25
	shield.z_as_relative = false
	shield.z_index = 12
	marker.add_child(shield)
	var line := Line2D.new()
	line.name = "Perimeter"
	line.z_as_relative = false
	line.z_index = 0
	line.points = _outline
	line.closed = true
	line.width = 1.5
	line.default_color = PERIMETER_COLOR
	marker.add_child(line)
	add_child(marker)
	_markers[id] = marker
	return marker


static func _perimeter_outline(tile_size: Vector2) -> PackedVector2Array:
	var radius := SiegeWindows.PERIMETER_RADIUS
	var corner := Vector2(-0.5, -radius - 0.5)
	var across := Vector2.RIGHT
	var down := Vector2.DOWN
	var points := PackedVector2Array()
	for _side in 4:
		for step in radius + 1:
			points.append(corner * tile_size)
			corner += across
			if step < radius:
				points.append(corner * tile_size)
				corner += down
		across = down
		down = Vector2(-down.y, down.x)
	return points
