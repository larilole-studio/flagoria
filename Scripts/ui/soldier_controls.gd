extends Node
## Presents local training and order controls on the main HUD.

const TrainChip := preload("res://Scripts/ui/barracks_train_chip.gd")

var _train_button: TrainChip
var _order_button: SoldierOrderRadial

@onready var _requests: SoldierRequests = $"../../World/Soldiers"
@onready var _map: TileMap = $"../../World/worldMap"


func _ready() -> void:
	set_process(false)
	if DisplayServer.get_name() != "headless":
		_create_controls.call_deferred()


func _create_controls() -> void:
	var hud := get_parent()
	var menu := hud.get_node("InGameMenu")
	_train_button = TrainChip.new()
	_train_button.name = "TrainButton"
	_train_button.hide()
	_train_button.pressed.connect(_requests.train_at_current_barracks)
	hud.add_child(_train_button)
	hud.move_child(_train_button, menu.get_index())

	_order_button = SoldierOrderRadial.new()
	_order_button.name = "SoldierOrderButton"
	_order_button.hide()
	_order_button.choice_confirmed.connect(_requests.choose_order)
	hud.add_child(_order_button)
	hud.move_child(_order_button, menu.get_index())
	set_process(true)


func _process(_delta: float) -> void:
	var offer := _requests.training_offer()
	_train_button.visible = not offer.is_empty()
	if _train_button.visible:
		_train_button.present(offer["cost"], offer["reason"])
		var canvas := _map.get_global_transform_with_canvas()
		var gate := canvas * _map.map_to_local(offer["anchor"])
		_train_button.place_at(gate, canvas * _map.to_local(offer["player_position"]))

	var order := _requests.local_order()
	_order_button.visible = not order.is_empty()
	if _order_button.visible:
		_order_button.show_current_order(order)
		HudToolRow.place_under_status(_order_button)
