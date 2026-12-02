class_name TraderPanel
extends PanelContainer

signal exchange_requested

var quoted := Vector2i.ZERO

@onready var _exchange: Button = $Body/Exchange
@onready var _feedback: Label = $Body/Feedback


func _ready() -> void:
	_exchange.pressed.connect(exchange_requested.emit)
	$Body/Header/Close.pressed.connect(hide)


func present(price: Vector2i, message := "") -> void:
	quoted = price
	_exchange.text = "%d wood  →  %d stone" % [price.x, price.y]
	_feedback.text = message


func set_trade_enabled(enabled: bool) -> void:
	_exchange.disabled = not enabled
