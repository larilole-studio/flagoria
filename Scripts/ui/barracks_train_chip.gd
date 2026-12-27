extends WorldTooltip
## Training offer anchored to the active barracks.

signal train_requested(quantity: int)

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _buttons: Dictionary[int, Button] = {}
var _prices: Dictionary[int, RichTextLabel] = {}
var _statuses: Dictionary[int, RichTextLabel] = {}
var _presented: Array[Dictionary] = []


func _ready() -> void:
	super._ready()
	add_to_group(&"precise_hud_hit")
	var quantities := SoldierRequests.TRAIN_QUANTITIES
	var rows := GridContainer.new()
	rows.name = "Rows"
	rows.columns = quantities.size()
	rows.add_theme_constant_override("h_separation", 6)
	rows.add_theme_constant_override("v_separation", 3)
	add_child(rows)

	var soldier := AtlasTexture.new()
	soldier.atlas = preload("res://Scripts/mechanics/npcs/soldier_art.gd").BLUE[1]
	soldier.region = Rect2(0, 0, 16, 16)
	for quantity in quantities:
		var button := Button.new()
		button.name = "TrainButton" if quantity == 1 else "Train%dButton" % quantity
		button.text = "Train %d" % quantity
		button.icon = soldier
		button.focus_mode = Control.FOCUS_NONE
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.custom_minimum_size.y = RoundHudStyle.HIT
		button.pressed.connect(train_requested.emit.bind(quantity))
		rows.add_child(button)
		register_action(button)
		_buttons[quantity] = button
	for quantity in quantities:
		_prices[quantity] = _resource_row(rows, "Price", quantity)
	for quantity in quantities:
		var status := _resource_row(rows, "Status", quantity)
		status.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)
		_statuses[quantity] = status


func present(presets: Array[Dictionary]) -> void:
	if presets == _presented:
		return
	_presented = presets
	for preset in presets:
		var quantity: int = preset["quantity"]
		var cost: Vector2i = preset["cost"]
		var reason: String = preset["reason"]
		var missing: Vector2i = preset["missing"]
		var button := _buttons[quantity]
		button.disabled = not reason.is_empty()
		button.accessibility_name = "Train %d, %d wood, %d stone" % [quantity, cost.x, cost.y]
		button.accessibility_description = reason
		ResourceAmounts.set_resource_line(_prices[quantity], ResourceAmounts.resource_price(cost))
		var status := (
			["Short "] + ResourceAmounts.resource_price(missing)
			if missing != Vector2i.ZERO
			else [reason]
		)
		ResourceAmounts.set_resource_line(_statuses[quantity], status)


static func _resource_row(rows: GridContainer, row_name: String, quantity: int) -> RichTextLabel:
	var row := ResourceAmounts.resource_line(10)
	row.name = row_name if quantity == 1 else row_name + str(quantity)
	rows.add_child(row)
	return row
