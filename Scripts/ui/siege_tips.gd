extends PanelContainer

const PROTECTED := TowerCapture.SiegeEncounter.PROTECTED_PERIMETER
const OWN_HOME := TowerCapture.SiegeEncounter.OWN_HOME_UNDER_SIEGE
const ALL := PROTECTED | OWN_HOME

var save_path := "user://siege_tips.cfg"
var _seen := 0
var _pending := 0
var _active := false

@onready var _menu := $"../InGameMenu"
@onready var _map: ParchmentMap = $"../ParchmentMap"
@onready var _layout := get_node("/root/HudLayout")
@onready var _capture: TowerCapture = $"../../World/TowerCapture"
@onready var _interaction: Interaction = $"../../World/Interaction"
@onready var _message: Label = $Rows/TipMessage
@onready var _guide: Button = $Rows/Actions/TipGuide
@onready var _dismiss: Button = $Rows/Actions/TipDismiss


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(save_path) == OK:
		_seen = int(config.get_value("siege", "seen", 0))
	_guide.pressed.connect(_open_guide)
	_dismiss.pressed.connect(_dismiss_tip)
	set_process(_seen & ALL != ALL)


func _process(_delta: float) -> void:
	if not _menu.is_visible_in_tree() or not is_instance_valid(_interaction.player):
		clear()
		return
	var wanted := ALL & ~(_seen | _pending)
	if wanted != 0:
		_pending |= _capture.siege_encounters(_interaction.player, wanted)
	var can_show: bool = (
		not _menu.is_open() and not _map.is_open() and not HudLayoutVisual.blocks_hud_actions()
	)
	if can_show and not _active and _pending != 0:
		var tip := OWN_HOME if _pending & OWN_HOME else PROTECTED
		_message.text = (
			"Your home castle is under siege" if tip == OWN_HOME else "Offline home protected"
		)
		_pending &= ~tip
		_seen |= tip
		var config := ConfigFile.new()
		config.set_value("siege", "seen", _seen)
		var result := config.save(save_path)
		if result != OK:
			push_warning("Could not save seen siege tips: " + error_string(result))
		_active = true
		size = get_combined_minimum_size()
		position = Vector2((get_viewport_rect().size.x - size.x) * 0.5, 74)
	visible = can_show and _active
	if visible:
		_keep_controls_clear()


func _keep_controls_clear() -> void:
	var occupied: Array[Rect2] = []
	for id in _layout.IDS:
		var control := get_parent().get_node_or_null(NodePath(_layout.PATHS[id])) as CanvasItem
		if control != null and control.is_visible_in_tree():
			occupied.append(_layout.control_hit_rect(id, get_parent()).grow(4.0))
	occupied.append(_menu.menu_button.get_global_rect().grow(4.0))
	for popup: Control in get_tree().get_nodes_in_group(&"world_tooltips"):
		if popup.get_parent() == get_parent() and popup.is_visible_in_tree():
			occupied.append(popup.get_global_rect().grow(4.0))
	var view := get_viewport_rect().grow(-4.0)
	var current := get_global_rect()
	if not HudLayoutVisual.rect_clear(current, view, occupied):
		global_position = HudLayoutVisual.nearest_clear_rect(current, view, occupied).position


func clear() -> void:
	_pending = 0
	_dismiss_tip()


func _open_guide() -> void:
	_menu.open_contextual_guide(&"sieges")
	_dismiss_tip()


func _dismiss_tip() -> void:
	_active = false
	hide()
	if _seen & ALL == ALL:
		set_process(false)
