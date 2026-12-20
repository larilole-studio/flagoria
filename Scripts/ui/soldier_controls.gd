extends Node
## Presents local training and order controls on the main HUD.

const TrainChip := preload("res://Scripts/ui/barracks_train_chip.gd")

var _training: TrainChip
var _order_button: SoldierOrderRadial

@onready var _requests: SoldierRequests = $"../../World/Soldiers"
@onready var _map: TileMap = $"../../World/worldMap"
@onready var _menu = $"../InGameMenu"
@onready var _scores: ScoreboardPanel = $"../ScoreboardPanel"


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
	hud.add_child(_training)
	hud.move_child(_training, _menu.get_index())

	_order_button = SoldierOrderRadial.new()
	_order_button.name = "SoldierOrderButton"
	_order_button.hide()
	_order_button.choice_confirmed.connect(_requests.choose_order)
	hud.add_child(_order_button)
	hud.move_child(_order_button, _menu.get_index())
	set_process(true)


func _process(_delta: float) -> void:
	var offer := _requests.training_offer()
	_training.visible = (
		not offer.is_empty() and not _menu.is_open() and not HudLayoutVisual.blocks_hud_actions()
	)
	if _training.visible:
		_training.present(offer["presets"])
		var canvas := _map.get_global_transform_with_canvas()
		var avoid := _scores.get_global_rect() if _scores.visible else Rect2()
		_training.place_at(canvas * _map.map_to_local(offer["anchor"]), avoid)

	var order := _requests.local_order()
	_order_button.visible = not order.is_empty()
	if _order_button.visible:
		_order_button.show_current_order(order)
		HudToolRow.place_under_status(_order_button)
