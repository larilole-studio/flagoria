extends Label
## Local terrain information for the tile at the player's feet.

const BIOME_NAMES := ["Oceanic", "Temperate", "Continental", "Archipelago Dense"]
const MARGIN := 12.0
const HUD_GAP := 4.0

@onready var _map = $"../../World/worldMap"
@onready var _game_settings := get_node("/root/GameSettings")
@onready var _hud := get_parent() as CanvasLayer


func _ready() -> void:
	_game_settings.show_coordinates_changed.connect(_set_active)
	get_viewport().size_changed.connect(_place_overlay, CONNECT_DEFERRED)
	$"../InGameMenu/HudLayoutEdit".closed.connect(_place_overlay)
	resized.connect(_place_overlay)
	_set_active(_game_settings.show_coordinates)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode != KEY_F3:
		return
	if not _hud.visible or _local_player() == null:
		return
	_set_active(not visible)
	get_viewport().set_input_as_handled()


func _set_active(active: bool) -> void:
	set_process(active)
	if active:
		_refresh()
	else:
		hide()


func _process(_delta: float) -> void:
	_refresh()


func _refresh() -> void:
	var player := _local_player() if _hud.visible else null
	if player == null:
		hide()
		return
	_show_cell(player)
	if not visible:
		_place_overlay()
		show()


func _local_player() -> Node2D:
	if not multiplayer.has_multiplayer_peer():
		return null
	return _map.get_parent().get_node_or_null(str(multiplayer.get_unique_id())) as Node2D


func _place_overlay() -> void:
	if not _hud.visible:
		return
	var view := get_viewport_rect().grow(-MARGIN)
	var inset := StatusPlateHud.safe_inset(self)
	view.position += inset
	view.size -= inset
	var panel_size := size * scale
	var top_center := Vector2(view.get_center().x - panel_size.x * 0.5, view.position.y).round()
	var occupied: Array[Rect2] = []
	var layout := get_node("/root/HudLayout")
	for id in layout.IDS:
		var rect: Rect2 = layout.control_hit_rect(id, _hud)
		if rect.has_area():
			occupied.append(rect.grow(HUD_GAP))
	for path in ["StatusPlate", "InGameMenu/MenuButton"]:
		var control := _hud.get_node(path) as Control
		occupied.append(control.get_global_rect().grow(HUD_GAP))
	position = (
		HudLayoutVisual.nearest_clear_rect(Rect2(top_center, panel_size), view, occupied).position
	)


func _show_cell(player: Node2D) -> void:
	var cell: Vector2i = _map.local_to_map(_map.to_local(player.global_position))
	var biome: int = _map.biome_at(cell)
	var name_text: String = BIOME_NAMES[biome] if _map.biome_frequency > 0 else "Biomes disabled"
	var details := "Tile %d, %d" % [cell.x, cell.y]
	if _map.use_archipelago_preset and _map.archipelago_world_extent > 0:
		var distance: int = _map.archipelago_world_extent - maxi(absi(cell.x), absi(cell.y))
		details += "  ·  Edge %d tiles" % maxi(0, distance)
	text = "%s\n%s" % [name_text, details]
