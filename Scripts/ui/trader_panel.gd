class_name TraderPanel
extends WorldTooltip

signal exchange_requested
signal armour_requested(hearts: int)
signal bombs_requested

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var quoted := Vector2i.ZERO
var _quote: RichTextLabel
var _feedback: RichTextLabel
var _shortage: RichTextLabel

@onready var _details: VBoxContainer = $Body/Details
@onready var _exchange: Button = $Body/Actions/Exchange
@onready var _armour: Array[Button] = [$Body/Armour/One, $Body/Armour/Two]
@onready var _bombs: Button = $Body/Bombs
@onready var _close: Button = $Body/Actions/Close


func _ready() -> void:
	super._ready()
	_quote = _resource_row("Quote")
	_feedback = _resource_row("Feedback")
	_shortage = _resource_row("Shortage")
	_shortage.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)
	_exchange.pressed.connect(exchange_requested.emit)
	_close.pressed.connect(hide)
	register_action(_exchange)
	register_action(_close)
	_bombs.icon = RoundHudStyle.texture("log")
	_bombs.pressed.connect(bombs_requested.emit)
	register_action(_bombs)
	for i in _armour.size():
		var hearts := i + 1
		var cost := hearts * TraderPost.ARMOUR_WOOD_PER_HEART
		var button := _armour[i]
		button.icon = RoundHudStyle.texture("log")
		button.text = "%d  +%d shield" % [cost, hearts]
		button.accessibility_name = "Buy %d shield hearts for %d wood" % [hearts, cost]
		button.pressed.connect(armour_requested.emit.bind(hearts))
		register_action(button)


func present(price: Vector2i, feedback: Array = []) -> void:
	quoted = price
	_exchange.accessibility_name = "Trade, %d wood for %d stone" % [price.x, price.y]
	ResourceAmounts.set_resource_line(_quote, ResourceAmounts.trade_offer(price))
	_feedback.visible = not feedback.is_empty()
	if _feedback.visible:
		ResourceAmounts.set_resource_line(_feedback, feedback)


func update_availability(wood: int, pending: bool, armour: int, bombs: int) -> void:
	var missing := maxi(quoted.x - wood, 0)
	_exchange.disabled = pending or missing > 0
	var bundle := mini(TraderPost.BOMB_BUNDLE, PlayerHealth.MAX_BOMBS - bombs)
	_bombs.disabled = pending or bundle == 0 or wood < TraderPost.BOMB_WOOD_PRICE
	_bombs.text = (
		"Bomb pouch full" if bundle == 0 else "%d  +%d bombs" % [TraderPost.BOMB_WOOD_PRICE, bundle]
	)
	_bombs.accessibility_name = (
		"Bomb pouch full"
		if bundle == 0
		else "Buy %d bombs for %d wood" % [bundle, TraderPost.BOMB_WOOD_PRICE]
	)
	for i in _armour.size():
		_armour[i].disabled = (
			pending
			or wood < (i + 1) * TraderPost.ARMOUR_WOOD_PER_HEART
			or armour >= PlayerHealth.MAX_ARMOUR - i * 2
		)
	_shortage.visible = missing > 0
	if _shortage.visible:
		ResourceAmounts.set_resource_line(
			_shortage, ["Short "] + ResourceAmounts.resource_amount("log", str(missing))
		)


func _resource_row(row_name: String) -> RichTextLabel:
	var row := ResourceAmounts.resource_line(10)
	row.name = row_name
	row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_details.add_child(row)
	return row
