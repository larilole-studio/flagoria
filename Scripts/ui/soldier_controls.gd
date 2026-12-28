extends Node
## Presents local training and order controls on the main HUD.

const TrainChip := preload("res://Scripts/ui/barracks_train_chip.gd")

var _training: TrainChip
var _order_button: SoldierOrderStrip
var _nearby_anchor := Vector2i.MAX
var _dismissed := false

@onready var _requests: SoldierRequests = $"../../World/Soldiers"
@onready var _map: TileMap = $"../../World/worldMap"
@onready var _interaction: Interaction = $"../../World/Interaction"
@onready var _menu = $"../InGameMenu"
@onready var _scores: ScoreboardPanel = $"../ScoreboardPanel"
@onready var _upgrades := $"../ProductionUpgradePopup"


func _ready() -> void:
	set_process(false)
	if DisplayServer.get_name() != "headless":
		_create_controls.call_deferred()


func _create_controls() -> void:
	var hud := get_parent()
	_training = TrainChip.new()
	_training.name = "BarracksTrain"
	_training.hide()
	_training.train_requested.connect(_requests.train_at_current_barracks)
	_training.armour_requested.connect(func() -> void: _requests.buy_armour(_nearby_anchor))
	hud.add_child(_training)
	hud.move_child(_training, _menu.get_index())

	_order_button = SoldierOrderStrip.new()
	_order_button.name = "SoldierOrderButton"
	_order_button.hide()
	hud.add_child(_order_button)
	hud.move_child(_order_button, _menu.get_index())
	set_process(true)


func _input(event: InputEvent) -> void:
	if (
		event.device == InputEvent.DEVICE_ID_EMULATION
		or not event.is_pressed()
		or event.is_canceled()
	):
		return
	if not (
		event is InputEventScreenTouch
		or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	):
		return
	if _nearby_anchor == Vector2i.MAX or _menu.is_open() or HudLayoutVisual.blocks_hud_actions():
		return
	if not is_instance_valid(_interaction.player) or _interaction.touch_on_hud(event.position):
		return
	if _training.visible:
		_dismissed = true
	elif _dismissed:
		var world_pos := _interaction.to_world(event.position)
		var entry: Dictionary = _map.structure_placement_at(
			_map.local_to_map(_map.to_local(world_pos))
		)
		if entry.get("anchor") == _nearby_anchor:
			_dismissed = false


func _process(_delta: float) -> void:
	var player = _interaction.player
	var command: SoldierCommand
	if is_instance_valid(player):
		command = player.get_node_or_null("SoldierCommand") as SoldierCommand
	var offer := _requests.training_offer()
	var anchor: Vector2i = offer.get("anchor", Vector2i.MAX)
	if anchor != _nearby_anchor:
		_nearby_anchor = anchor
		_dismissed = false
	_training.visible = (
		not offer.is_empty()
		and not _dismissed
		and not _upgrades.shows_barracks_at(anchor)
		and (command == null or not command.is_aiming())
		and not _menu.is_open()
		and not HudLayoutVisual.blocks_hud_actions()
	)
	if _training.visible:
		_training.present(offer)
		var canvas := _map.get_global_transform_with_canvas()
		var avoid := _scores.get_global_rect() if _scores.visible else Rect2()
		_training.place_at(canvas * _map.map_to_local(anchor), false, avoid)

	_order_button.bind_command(command)
	_order_button.update_orders()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_instance_valid(_order_button) or not _order_button.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_4:
		_order_button.toggle()
		get_viewport().set_input_as_handled()
