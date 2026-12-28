extends WorldTooltip
## Training offer anchored to the active barracks.

signal train_requested(quantity: int)
signal armour_requested

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _buttons: Dictionary[int, Button] = {}
var _prices: Dictionary[int, RichTextLabel] = {}
var _statuses: Dictionary[int, RichTextLabel] = {}
var _presented: Array[Dictionary] = []
var _armour: Button
var _armour_quote: RichTextLabel
var _armour_status: RichTextLabel
var _armour_reason := ""
var _armour_missing := 0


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

	_armour = Button.new()
	_armour.name = "ArmourButton"
	_armour.text = "Armour Upgrade"
	_armour.accessibility_name = "Armour Upgrade, %d stone" % SoldierStats.ARMOUR_COST.y
	_armour.focus_mode = Control.FOCUS_NONE
	_armour.custom_minimum_size.y = RoundHudStyle.HIT
	_armour.pressed.connect(armour_requested.emit)
	rows.add_child(_armour)
	register_action(_armour)
	_armour_quote = _resource_row(rows, "ArmourPrice")
	ResourceAmounts.set_resource_line(
		_armour_quote, ResourceAmounts.resource_price(SoldierStats.ARMOUR_COST)
	)
	_armour_status = _resource_row(rows, "ArmourStatus")
	_armour_status.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)


func present(offer: Dictionary) -> void:
	_present_armour(offer["armour_reason"], offer["armour_missing"])
	var presets: Array[Dictionary] = offer["presets"]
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


func _present_armour(reason: String, missing: int) -> void:
	if reason == _armour_reason and missing == _armour_missing:
		return
	_armour_reason = reason
	_armour_missing = missing
	var purchased := reason == "Armour upgraded"
	_armour.disabled = not reason.is_empty()
	_armour.text = reason if purchased else "Armour Upgrade"
	_armour.accessibility_description = reason
	_armour_quote.visible = not purchased
	_armour_status.visible = not reason.is_empty() and not purchased
	if _armour_status.visible:
		ResourceAmounts.set_resource_line(
			_armour_status,
			(
				["Short "] + ResourceAmounts.resource_price(Vector2i(0, missing))
				if missing > 0 and reason == BuildCosts.NOT_ENOUGH_STONE
				else [reason]
			)
		)


static func _resource_row(rows: GridContainer, row_name: String, quantity := 1) -> RichTextLabel:
	var row := ResourceAmounts.resource_line(10)
	row.name = row_name if quantity == 1 else row_name + str(quantity)
	rows.add_child(row)
	return row
