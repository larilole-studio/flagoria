extends VBoxContainer

signal duration_changed(seconds: float)

const Stage := preload("res://Scripts/ui/studio_projectile_stage.gd")
const DEFAULT_DISTANCE := {Stage.Shot.BOMB: 120.0, Stage.Shot.SPIT: 64.0, Stage.Shot.BOLT: 90.0}
const FIELDS := {
	Stage.Shot.BOMB:
	{
		&"speed": ["Flight speed", 1.0, 1000.0, 1.0, "px/s"],
		&"max_range": ["Range", 40.0, 400.0, 1.0, "px"],
		&"arc_height": ["Arc height", 1.0, 96.0, 1.0, "px"],
		&"fuse_seconds": ["Fuse", 0.2, 5.0, 0.05, "s"],
		&"blast_seconds": ["Blast effect", 0.01, 3.0, 0.01, "s"],
		&"cooldown_seconds": ["Cooldown", 0.2, 10.0, 0.05, "s"],
	},
	Stage.Shot.SPIT:
	{
		&"speed": ["Flight speed", 1.0, 500.0, 1.0, "px/s"],
		&"flight_range": ["Range", 1.0, 450.0, 1.0, "px"],
		&"impact_seconds": ["Impact effect", 0.01, 3.0, 0.01, "s"],
	},
	Stage.Shot.BOLT:
	{
		&"speed": ["Flight speed", 1.0, 1000.0, 1.0, "px/s"],
		&"max_flight_seconds": ["Flight limit", 0.01, 10.0, 0.01, "s"],
		&"impact_seconds": ["Impact effect", 0.01, 3.0, 0.01, "s"],
	},
}

var stage: Stage
var draft: Resource
var source_path: String
var _shot := Stage.Shot.BOMB

@onready var distance: SpinBox = $Distance
@onready var phases: Label = $Phases
@onready var fields: VBoxContainer = $Scroll/Fields


func _ready() -> void:
	distance.value_changed.connect(func(_value: float) -> void: _refresh())


func show_shot(type: Stage.Shot) -> void:
	_shot = type
	match type:
		Stage.Shot.BOMB:
			draft = stage.bomb
			source_path = BombShot.TIMING.resource_path
		Stage.Shot.SPIT:
			draft = stage.spit
			source_path = MobSpitProjectile.TIMING.resource_path
		Stage.Shot.BOLT:
			draft = stage.bolt
			source_path = TowerGuns.TIMING.resource_path
	distance.set_value_no_signal(DEFAULT_DISTANCE[type])
	for child in fields.get_children():
		fields.remove_child(child)
		child.queue_free()
	for property: StringName in FIELDS[type]:
		var definition: Array = FIELDS[type][property]
		var label := Label.new()
		label.text = definition[0]
		fields.add_child(label)
		var field := SpinBox.new()
		field.name = property
		field.accessibility_name = definition[0]
		field.min_value = definition[1]
		field.max_value = definition[2]
		field.step = definition[3]
		field.suffix = definition[4]
		field.value = draft.get(property)
		fields.add_child(field)
		field.value_changed.connect(_change_property.bind(property))
	_refresh()


func reload_draft(value: Resource) -> void:
	match _shot:
		Stage.Shot.BOMB:
			stage.bomb = value as BombTiming
		Stage.Shot.SPIT:
			stage.spit = value as SpitTiming
		Stage.Shot.BOLT:
			stage.bolt = value as BoltTiming
	draft = value
	for property: StringName in FIELDS[_shot]:
		var field := fields.get_node(NodePath(property)) as SpinBox
		field.set_value_no_signal(draft.get(property))
	_refresh()


func _change_property(value: float, property: StringName) -> void:
	draft.set(property, value)
	_refresh()


func _refresh() -> void:
	var duration := stage.configure(_shot, distance.value)
	var arrival := stage.travel_seconds
	var lines := PackedStringArray(["Release 0.00 s"])
	match _shot:
		Stage.Shot.BOMB:
			lines.append("Land %.2f s" % arrival)
			lines.append("Blast %.2f s" % (arrival + stage.fuse_seconds))
		Stage.Shot.SPIT:
			lines.append(("Collision %.2f s" if stage.hit else "Range limit %.2f s") % arrival)
		Stage.Shot.BOLT:
			lines.append(("Arrival %.2f s" if stage.hit else "Flight limit %.2f s") % arrival)
	if stage.impact_seconds > 0.0:
		lines.append("Effect ends %.2f s" % duration)
	phases.text = "\n".join(lines)
	duration_changed.emit(duration)
