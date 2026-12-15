extends Label
## Local terrain information for the tile at the player's feet.

const BIOME_NAMES := ["Oceanic", "Temperate", "Continental", "Archipelago Dense"]

@onready var _map = $"../../World/worldMap"


func _ready() -> void:
	set_process(false)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode != KEY_F3:
		return
	var player := _local_player()
	if player == null:
		return
	visible = not visible
	set_process(visible)
	if visible:
		_show_cell(player)
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var player := _local_player()
	if player == null:
		hide()
		set_process(false)
		return
	_show_cell(player)


func _local_player() -> Node2D:
	return _map.get_parent().get_node_or_null(str(multiplayer.get_unique_id())) as Node2D


func _show_cell(player: Node2D) -> void:
	var cell: Vector2i = _map.local_to_map(_map.to_local(player.global_position))
	var biome: int = _map.biome_at(cell)
	var name_text: String = BIOME_NAMES[biome] if _map.biome_frequency > 0 else "Biomes disabled"
	var details := "Tile %d, %d" % [cell.x, cell.y]
	if _map.use_archipelago_preset and _map.archipelago_world_extent > 0:
		var distance: int = _map.archipelago_world_extent - maxi(absi(cell.x), absi(cell.y))
		details += "  ·  Edge %d tiles" % maxi(0, distance)
	text = "%s\n%s" % [name_text, details]
