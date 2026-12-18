extends Node

const TOUCH_TARGET_HEIGHT := 44.0

@onready var body: BoxContainer = $"../Margin/Rows/Body"
@onready var browser: Control = body.get_node("Browser")
@onready var preview: Control = body.get_node("Preview")
@onready var playhead: HSlider = $"../Margin/Rows/Timeline/Position"


func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var portrait := viewport_size.y > viewport_size.x
	if body.vertical != portrait:
		body.vertical = portrait
	browser.size_flags_vertical = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL
	preview.size_flags_stretch_ratio = 2.0 if portrait else 1.0
	playhead.custom_minimum_size.y = TOUCH_TARGET_HEIGHT if portrait else 0.0
