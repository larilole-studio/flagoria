extends VBoxContainer

signal duration_changed(seconds: float)
signal pose_changed(cell: Vector2i, tint: Color)

const STATES := ["attack", "idle", "walk", "hurt"]

var draft: MobTiming
var _type := ""
var _state := "attack"

@onready var state: OptionButton = $State
@onready var frame_rate: SpinBox = $FrameRate
@onready var windup: SpinBox = $Windup
@onready var recovery: SpinBox = $Recovery
@onready var cues: Label = $Cues
@onready var phase: Label = $Phase


func _ready() -> void:
	draft = (
		ResourceLoader.load(MobCatalog.TIMING.resource_path, "", ResourceLoader.CACHE_MODE_IGNORE)
		as MobTiming
	)
	for item in STATES:
		state.add_item(item.capitalize())
	state.select(0)
	state.item_selected.connect(_select_state)
	frame_rate.value_changed.connect(_change_frame_rate)
	windup.value_changed.connect(_change_windup)
	recovery.value_changed.connect(_change_recovery)


func show_mob(type: String) -> void:
	_type = type
	_configure_state()


func reload_draft(resource: MobTiming) -> void:
	draft = resource
	_configure_state()


func scrub(seconds: float) -> void:
	var block := _state
	var frame_time := seconds
	var tint := Color.WHITE
	phase.text = _state.capitalize()
	if _type == MobCatalog.SPITTER:
		tint = Spitter.TINT
		if _state == "attack":
			if seconds < draft.spitter_windup:
				tint = Spitter.GLOW
				phase.text = "Wind-up"
			else:
				block = "walk"
				frame_time -= draft.spitter_windup
				phase.text = "Recovery" if frame_time < draft.spitter_cooldown else "Ready"
	elif _state == "attack":
		block = "walk"
		phase.text = "Recovery" if seconds < draft.contact_pause else "Ready"
		if seconds == 0.0:
			phase.text = "Contact"
	pose_changed.emit(MobCatalog.frame(block, MobCatalog.DOWN, frame_time, draft), tint)


func _select_state(index: int) -> void:
	_state = STATES[index]
	_configure_state()


func _configure_state() -> void:
	var attack := _state == "attack"
	var ranged := _type == MobCatalog.SPITTER
	var block := "walk" if attack and not ranged else _state
	var cadence: MobAnimationCadence = draft.animations[block]
	frame_rate.set_value_no_signal(cadence.fps)
	windup.visible = attack and ranged
	windup.set_value_no_signal(draft.spitter_windup)
	recovery.visible = attack
	recovery.set_value_no_signal(draft.spitter_cooldown if ranged else draft.contact_pause)
	_update_duration()


func _update_duration() -> void:
	cues.visible = _state == "attack"
	if _state != "attack":
		var cadence: MobAnimationCadence = draft.animations[_state]
		duration_changed.emit(float(cadence.frames) / cadence.fps)
	elif _type == MobCatalog.SPITTER:
		var finish := draft.spitter_windup + draft.spitter_cooldown
		cues.text = "Release %.2f s\nReady %.2f s" % [draft.spitter_windup, finish]
		duration_changed.emit(finish)
	else:
		cues.text = "Contact 0.00 s\nReady %.2f s" % draft.contact_pause
		duration_changed.emit(draft.contact_pause)


func _change_frame_rate(value: float) -> void:
	var block := "walk" if _state == "attack" and _type != MobCatalog.SPITTER else _state
	draft.animations[block].fps = value
	_update_duration()


func _change_windup(value: float) -> void:
	draft.spitter_windup = value
	_update_duration()


func _change_recovery(value: float) -> void:
	if _type == MobCatalog.SPITTER:
		draft.spitter_cooldown = value
	else:
		draft.contact_pause = value
	_update_duration()
