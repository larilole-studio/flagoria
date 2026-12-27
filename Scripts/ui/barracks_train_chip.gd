extends WorldTooltip
## Training offer anchored to the active barracks.

signal train_requested
signal armour_requested

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _train: Button
var _armour: Button
var _armour_quote: RichTextLabel
var _armour_status: RichTextLabel
var _armour_reason := "unavailable"
var _armour_missing := Vector2i.ZERO
var _quote: RichTextLabel
var _status: RichTextLabel
var _price := Vector2i(-1, -1)
var _reason := ""
var _missing := Vector2i.ZERO


func _ready() -> void:
	super._ready()
	add_to_group(&"precise_hud_hit")
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	add_child(rows)
	_quote = _resource_row(rows, "Price")
	_status = _resource_row(rows, "Status")
	_status.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)

	var soldier := AtlasTexture.new()
	soldier.atlas = preload("res://Scripts/mechanics/npcs/soldier_art.gd").BLUE[1]
	soldier.region = Rect2(0, 0, 16, 16)
	_train = Button.new()
	_train.name = "TrainButton"
	_train.text = "Train"
	_train.icon = soldier
	_train.focus_mode = Control.FOCUS_NONE
	_train.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_train.custom_minimum_size.y = RoundHudStyle.HIT
	_train.pressed.connect(train_requested.emit)
	rows.add_child(_train)
	register_action(_train)

	_armour_quote = _resource_row(rows, "ArmourPrice")
	ResourceAmounts.set_resource_line(
		_armour_quote, ResourceAmounts.resource_price(SoldierStats.ARMOUR_COST)
	)
	_armour_status = _resource_row(rows, "ArmourStatus")
	_armour_status.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)
	_armour = Button.new()
	_armour.name = "ArmourButton"
	_armour.text = "Armour Upgrade"
	_armour.accessibility_name = "Armour Upgrade, %d stone" % SoldierStats.ARMOUR_COST.y
	_armour.focus_mode = Control.FOCUS_NONE
	_armour.custom_minimum_size.y = RoundHudStyle.HIT
	_armour.pressed.connect(armour_requested.emit)
	rows.add_child(_armour)
	register_action(_armour)


func present(offer: Dictionary, balance: Vector2i) -> void:
	_present_armour(offer["armour_reason"], balance)
	var price: Vector2i = offer["cost"]
	var reason: String = offer["reason"]
	var missing := Vector2i.ZERO
	match reason:
		BuildCosts.NOT_ENOUGH_WOOD, BuildCosts.NOT_ENOUGH_STONE, BuildCosts.NOT_ENOUGH_WOOD_AND_STONE:
			missing = (price - balance).max(Vector2i.ZERO)
	if price == _price and reason == _reason and missing == _missing:
		return
	_price = price
	_reason = reason
	_missing = missing
	_train.disabled = not reason.is_empty()
	_train.accessibility_name = "Train, %d wood, %d stone" % [price.x, price.y]
	_train.accessibility_description = reason
	ResourceAmounts.set_resource_line(_quote, ResourceAmounts.resource_price(price))
	_status.visible = _train.disabled
	if _status.visible:
		var status := (
			["Short "] + ResourceAmounts.resource_price(missing)
			if missing != Vector2i.ZERO
			else [reason]
		)
		ResourceAmounts.set_resource_line(_status, status)


func _present_armour(reason: String, balance: Vector2i) -> void:
	var missing := Vector2i.ZERO
	if reason == BuildCosts.NOT_ENOUGH_STONE:
		missing = Vector2i(0, SoldierStats.ARMOUR_COST.y - balance.y)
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
			["Short "] + ResourceAmounts.resource_price(missing) if missing.y > 0 else [reason]
		)


static func _resource_row(rows: VBoxContainer, row_name: String) -> RichTextLabel:
	var row := ResourceAmounts.resource_line(10)
	row.name = row_name
	row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.add_child(row)
	return row
