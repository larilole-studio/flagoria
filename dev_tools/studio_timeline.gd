extends HBoxContainer

signal scrubbed(seconds: float)

const FRAME := 1.0 / 60.0
var _playing := false
var _scrub_finger := -1

@onready var play: Button = $Play
@onready var loop: CheckButton = $Loop
@onready var position_slider: HSlider = $Position
@onready var clock: Label = $Clock


func _ready() -> void:
	play.pressed.connect(func() -> void: _set_playing(not _playing))
	$Step.pressed.connect(_step)
	position_slider.value_changed.connect(_scrub)
	position_slider.gui_input.connect(_scrub_touch)
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)


func configure(duration: float) -> void:
	_set_playing(false)
	position_slider.max_value = duration
	position_slider.set_value_no_signal(0.0)
	_scrub(0.0)


func _process(delta: float) -> void:
	var next := position_slider.value + delta
	var duration := position_slider.max_value
	if next >= duration:
		_set_playing(loop.button_pressed)
		next = fposmod(next, duration) if loop.button_pressed else duration
	position_slider.value = next


func _step() -> void:
	_set_playing(false)
	position_slider.value = minf(position_slider.value + FRAME, position_slider.max_value)


func _set_playing(playing: bool) -> void:
	_playing = playing
	set_process(playing)
	play.text = "Pause" if playing else "Play"
	if playing and position_slider.value >= position_slider.max_value:
		position_slider.value = 0.0


func _scrub(seconds: float) -> void:
	clock.text = "%.2f / %.2f s" % [seconds, position_slider.max_value]
	scrubbed.emit(seconds)


func _scrub_touch(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouse:
			position_slider.accept_event()
		return
	if event is InputEventScreenTouch:
		if event.pressed and _scrub_finger == -1:
			_scrub_finger = event.index
			_set_playing(false)
			_scrub_at(event.position.x)
		elif not event.pressed and event.index == _scrub_finger:
			_scrub_finger = -1
		else:
			return
	elif event is InputEventScreenDrag and event.index == _scrub_finger:
		_scrub_at(event.position.x)
	else:
		return
	position_slider.accept_event()


func _scrub_at(x: float) -> void:
	var grabber_width := 0.0
	if position_slider.get_theme_constant("center_grabber") == 0:
		grabber_width = position_slider.get_theme_icon("grabber").get_width()
	var travel := position_slider.size.x - grabber_width
	var fraction := clampf((x - grabber_width * 0.5) / maxf(travel, 1.0), 0.0, 1.0)
	position_slider.ratio = 1.0 - fraction if position_slider.is_layout_rtl() else fraction


func _on_visibility_changed() -> void:
	if not is_visible_in_tree() and is_node_ready():
		_scrub_finger = -1
		_set_playing(false)
