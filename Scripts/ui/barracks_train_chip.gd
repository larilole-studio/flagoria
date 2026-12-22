extends WorldTooltip
## Training offer anchored to the active barracks.

signal train_requested

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _train: Button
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


func present(price: Vector2i, reason: String, balance: Vector2i) -> void:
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


static func _resource_row(rows: VBoxContainer, row_name: String) -> RichTextLabel:
	var row := ResourceAmounts.resource_line(10)
	row.name = row_name
	row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.add_child(row)
	return row
