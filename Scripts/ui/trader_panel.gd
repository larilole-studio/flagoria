class_name TraderPanel
extends PanelContainer

signal exchange_requested

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var quoted := Vector2i.ZERO
var _offer_line: RichTextLabel

@onready var _exchange: Button = $Body/Exchange
@onready var _feedback: RichTextLabel = $Body/Feedback


func _ready() -> void:
	_offer_line = ResourceAmounts.resource_button_line(_exchange)
	_exchange.pressed.connect(exchange_requested.emit)
	$Body/Header/Close.pressed.connect(hide)


func present(price: Vector2i, message := "", amount := Vector2i.ZERO) -> void:
	quoted = price
	_exchange.accessibility_name = "%d wood for %d stone" % [price.x, price.y]
	ResourceAmounts.set_resource_line(
		_offer_line,
		(
			ResourceAmounts.resource_amount("log", str(price.x))
			+ ["  →  "]
			+ ResourceAmounts.resource_amount("stone", str(price.y))
		)
	)
	var feedback := [message]
	if amount != Vector2i.ZERO:
		feedback.append_array(ResourceAmounts.resource_price(amount))
	ResourceAmounts.set_resource_line(_feedback, feedback)


func set_trade_enabled(enabled: bool) -> void:
	_exchange.disabled = not enabled
	_offer_line.modulate.a = 1.0 if enabled else 0.55
