extends HBoxContainer

signal scrubbed(seconds: float)

const FRAME := 1.0 / 60.0
var _playing := false

@onready var play: Button = $Play
@onready var loop: CheckButton = $Loop
@onready var position_slider: HSlider = $Position
@onready var clock: Label = $Clock


func _ready() -> void:
	play.pressed.connect(func() -> void: _set_playing(not _playing))
	$Step.pressed.connect(_step)
	position_slider.value_changed.connect(_scrub)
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


func _on_visibility_changed() -> void:
	if not is_visible_in_tree() and is_node_ready():
		_set_playing(false)
