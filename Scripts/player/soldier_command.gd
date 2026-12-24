class_name SoldierCommand
extends Node2D
## Local Command input and ground overlays. SoldierRequests owns simulation.

signal scope_changed

const SplitPopover := preload("res://Scripts/ui/soldier_split_popover.gd")

const NO_POINTER := -1
const MOUSE := -2
const SELECTION_RING := preload("res://art/soldiers/selection_ring.png")
const MOVE_BLUE := preload("res://art/soldiers/move_marker.png")
const MOVE_RED := preload("res://art/soldiers/move_marker_red.png")
const MARKER_SIZE := Vector2(16, 16)

var _selected_name := ""
var _all_selected := false
var _strip_open := false
var _aim_names := PackedStringArray()
var _map_pointer := NO_POINTER
var _map_down := Vector2.ZERO
var _map_target := Vector2.ZERO
var _map_dragged := false
var _ordered := PackedStringArray()
var _marker := Vector2.ZERO
var _marker_left := 0.0
var _saw_move := false
var _move_mode: SoldierMoveMode
var _split_popup: SplitPopover
var _split_hint: Label
var _split_unit: Soldier
var _map_company: Soldier
var _request_sequence := 0
var _pending_sequence := 0
var _pending_target := Vector2.ZERO
var _pending_names := PackedStringArray()
var _pending_aimed := false

@onready var _player = get_parent()
@onready var _interaction := _player.get_node_or_null("../Interaction") as Interaction
@onready var _requests: SoldierRequests = _player.get_node_or_null("../Soldiers")
@onready var _hud := get_node_or_null("/root/Flagoria/CanvasLayer1") as CanvasLayer
@onready var _wheel := get_node_or_null("/root/Flagoria/CanvasLayer1/ToolWheel") as ToolWheel
@onready var _menu = get_node_or_null("/root/Flagoria/CanvasLayer1/InGameMenu")
@onready var _zoom = _player.get_node_or_null("Camera2D/MapZoom")


func _ready() -> void:
	z_index = 3
	texture_filter = TEXTURE_FILTER_NEAREST
	if _requests != null:
		_requests.map_order_result.connect(_map_order_result)


func owned_count() -> int:
	return _count(_owned_names())


func selected_count() -> int:
	return _count(selected_names())


func selected_names() -> PackedStringArray:
	var owned := _owned_names()
	if _all_selected:
		return owned
	if _selected_name in owned:
		return PackedStringArray([_selected_name])
	return PackedStringArray()


func all_selected() -> bool:
	return _all_selected


func can_open_orders() -> bool:
	return _can_play() and owned_count() > 0


func set_strip_open(open: bool) -> void:
	_strip_open = open


func select_all() -> void:
	cancel_map_order()
	_selected_name = ""
	_all_selected = true
	scope_changed.emit()


func choose_order(order: String) -> void:
	var names := selected_names()
	if names.is_empty() or not _can_play():
		return
	cancel_map_order()
	if order in ["follow", "hold"]:
		_send_move(Vector2.ZERO, names, order)
		return
	if not is_instance_valid(_move_mode):
		_move_mode = SoldierMoveMode.new()
		_move_mode.name = SoldierMoveMode.NODE_NAME
		_move_mode.hud_at = _on_hud
		_move_mode.send_destination = _send_aimed
		_move_mode.hold_here = choose_order.bind("hold")
		_hud.get_parent().add_child(_move_mode)
		tree_exiting.connect(_move_mode.queue_free)
	_aim_names = names
	var action := "Defend" if order == "guard" else "Focus attack"
	var target := "a point" if order == "guard" else "an enemy"
	_move_mode.arm(
		order, "%s with %d of %d · Tap %s" % [action, _count(names), owned_count(), target]
	)


func cancel_map_order() -> void:
	_close_split()
	if is_instance_valid(_move_mode):
		_move_mode.cancel()
	if _pending_aimed:
		_pending_sequence = 0


func is_aiming() -> bool:
	return is_instance_valid(_move_mode) and _move_mode.active


func open_split() -> void:
	if _can_split():
		var unit := _unit(_selected_name)
		if _is_company(unit):
			_open_split(unit)


func _owned_names() -> PackedStringArray:
	var names := PackedStringArray()
	if _requests != null:
		var peer := multiplayer.get_unique_id()
		for unit: Soldier in _requests.soldiers():
			if unit.is_owned_alive(peer):
				names.append(str(unit.name))
	return names


func _unit(unit_name: String) -> Soldier:
	if unit_name.is_empty():
		return null
	return _requests.get_node_or_null(NodePath(unit_name)) as Soldier


func _count(names: PackedStringArray) -> int:
	var total := 0
	for unit_name in names:
		total += _unit(unit_name).member_count()
	return total


func _send_aimed(at: Vector2, order: String) -> bool:
	if not _can_play() or _aim_names != selected_names() or _pending_sequence != 0:
		return false
	return _send_move(get_canvas_transform().affine_inverse() * at, _aim_names, order, true)


func _can_play() -> bool:
	if (
		not is_inside_tree()
		or _hud == null
		or not _hud.visible
		or _requests == null
		or _player.health.is_dead()
	):
		return false
	var parchment := get_tree().get_first_node_in_group(ParchmentMap.GROUP)
	return (
		_wheel != null
		and _menu != null
		and _interaction != null
		and not HudLayoutVisual.blocks_hud_actions()
		and not _wheel.is_open()
		and not _menu.is_open()
		and not (
			_interaction.mode == Interaction.Mode.INTERACT and _interaction.build.tracks_pointer()
		)
		and (parchment == null or not parchment.is_open())
		and not get_tree().has_group(RadialMenu.INPUT_CAPTURE_GROUP)
	)


func _can_split() -> bool:
	return _can_play() and not is_aiming()


func _process(delta: float) -> void:
	if _player.health.is_dead():
		_selected_name = ""
		_all_selected = false
	if is_aiming() and (not _can_play() or selected_names() != _aim_names):
		cancel_map_order()
	if not _selected_name.is_empty() and selected_names().is_empty():
		_selected_name = ""
		scope_changed.emit()
	if is_instance_valid(_split_popup) and _split_popup.visible:
		if not _can_split() or not _is_company(_split_unit):
			_close_split()
		else:
			_split_popup.place_at(_split_unit.get_global_transform_with_canvas().origin, true)
	if _marker_left > 0.0:
		queue_redraw()
		_marker_left -= delta
		var moving := false
		for unit_name in _ordered:
			var unit := _requests.get_node_or_null(NodePath(unit_name)) as Soldier
			if unit != null and unit.order in ["move", "guard"]:
				moving = true
				break
		if _saw_move and not moving:
			_marker_left = 0.0
		_saw_move = _saw_move or moving
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_map_pointer = NO_POINTER
		cancel_map_order()


func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event.is_action_pressed("ui_cancel") and is_instance_valid(_split_unit):
		_close_split()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.canceled:
			_map_pointer = NO_POINTER
			return
		_map_press(event.index, event.position, event.pressed)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_map_press(MOUSE, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_move_pointer(event.index, event.position)
	elif event is InputEventMouseMotion:
		_move_pointer(MOUSE, event.position)


func _move_pointer(pointer: int, pos: Vector2) -> void:
	if pointer == _map_pointer and pos.distance_to(_map_down) > AttackAim.TOUCH_DEAD_ZONE:
		_map_dragged = true


func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch and event.pressed:
		_begin_map_tap(event.index, event.position)
	elif (
		event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	):
		_begin_map_tap(MOUSE, event.position)


func _begin_map_tap(pointer: int, pos: Vector2) -> void:
	if not _can_split() or _on_hud(pos):
		return
	_map_target = get_canvas_transform().affine_inverse() * pos
	_map_company = _company_at(_map_target)
	if _map_company == null and not is_instance_valid(_split_unit):
		return
	_map_pointer = pointer
	_map_down = pos
	_map_dragged = false
	if pointer == MOUSE:
		get_viewport().set_input_as_handled()


func _map_press(pointer: int, pos: Vector2, pressed: bool) -> void:
	if pressed:
		if _map_pointer != pointer:
			_map_pointer = NO_POINTER
		if is_instance_valid(_split_unit) and _on_hud(pos):
			if not _split_popup.get_global_rect().has_point(pos):
				_close_split()
		return
	if pointer != _map_pointer:
		return
	_map_pointer = NO_POINTER
	if pointer == MOUSE:
		get_viewport().set_input_as_handled()
	if (
		not _can_split()
		or _map_dragged
		or pos.distance_to(_map_down) > AttackAim.TOUCH_DEAD_ZONE
		or _on_hud(pos)
	):
		return
	if is_instance_valid(_split_unit):
		if not is_instance_valid(_map_company):
			_send_split(_map_target)
		_close_split()
	elif _selectable(_map_company):
		_selected_name = str(_map_company.name)
		_all_selected = false
		scope_changed.emit()


func _selectable(unit: Soldier) -> bool:
	return (
		is_instance_valid(unit)
		and not unit.is_queued_for_deletion()
		and unit.is_owned_alive(multiplayer.get_unique_id())
		and unit.is_visible_in_tree()
	)


func _is_company(unit: Soldier) -> bool:
	return _selectable(unit) and unit.member_count() > 1


func _company_at(at: Vector2) -> Soldier:
	var picked: Soldier
	for unit: Soldier in _requests.soldiers():
		if _selectable(unit) and unit.map_hit(at):
			if picked == null or unit.global_position.y > picked.global_position.y:
				picked = unit
	return picked


func _open_split(unit: Soldier) -> void:
	if not is_instance_valid(_split_popup):
		_split_popup = SplitPopover.new()
		_split_popup.name = "SoldierSplitPopover"
		_hud.add_child(_split_popup)
		_split_hint = Label.new()
		_split_hint.text = "Tap a destination"
		_split_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_split_hint.add_theme_font_override("font", RadialMenu.PIXEL_FONT)
		_split_hint.add_theme_font_size_override("font_size", 8)
		_split_hint.add_theme_color_override("font_color", RadialMenu.GOLD)
		_split_hint.add_theme_color_override("font_outline_color", RadialMenu.INK)
		_split_hint.add_theme_constant_override("outline_size", 4)
		_split_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hud.add_child(_split_hint)
		_split_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_split_hint.position.y = 8.0
		tree_exiting.connect(_split_popup.queue_free)
		tree_exiting.connect(_split_hint.queue_free)
	_split_unit = unit
	_split_popup.present(unit.member_count())
	_split_popup.place_at(unit.get_global_transform_with_canvas().origin, true)
	_split_hint.show()
	queue_redraw()


func _close_split() -> void:
	_split_unit = null
	if is_instance_valid(_split_popup):
		_split_popup.hide()
		_split_hint.hide()


func _send_split(target: Vector2) -> void:
	if not _is_company(_split_unit):
		return
	_send_move(
		target,
		PackedStringArray([str(_split_unit.name)]),
		"move",
		false,
		_split_popup.count,
		_split_popup.total
	)


func _on_hud(pos: Vector2) -> bool:
	return _zoom != null and _zoom.starts_on_hud(pos)


func _send_move(
	target: Vector2,
	names: PackedStringArray,
	order := "move",
	aimed := false,
	send_count := 0,
	expected_count := 0
) -> bool:
	if names.is_empty():
		return false
	if multiplayer.is_server():
		if not _requests.host_move(
			multiplayer.get_unique_id(), names, target, order, send_count, expected_count
		):
			return false
		if aimed or send_count > 0:
			_show_marker(target, names)
		return true
	if order in ["follow", "hold"]:
		_requests.request_move.rpc_id(1, names, target, order)
		return true
	_request_sequence += 1
	_pending_sequence = _request_sequence
	_pending_target = target
	_pending_names = names.duplicate()
	_pending_aimed = aimed
	_requests.request_move.rpc_id(
		1, names, target, order, _pending_sequence, send_count, expected_count
	)
	return false


func _map_order_result(sequence: int, accepted: bool) -> void:
	if sequence != _pending_sequence:
		return
	_pending_sequence = 0
	if not accepted or _player.health.is_dead():
		return
	if _pending_aimed:
		if not is_instance_valid(_move_mode) or not _move_mode.active:
			return
		_move_mode.complete_destination()
	if _pending_aimed or not is_aiming():
		_show_marker(_pending_target, _pending_names)


func _show_marker(target: Vector2, names: PackedStringArray) -> void:
	_ordered = names.duplicate()
	_marker = target
	_marker_left = Tuning.value(&"command.marker_seconds")
	_saw_move = false


func _draw() -> void:
	var shown := _aim_names if is_aiming() else selected_names()
	if not _strip_open and not is_aiming() and _all_selected:
		shown = PackedStringArray()
	for unit_name in shown:
		var unit := _unit(unit_name)
		if unit != null and unit.visible:
			var feet := to_local(unit.global_position).round()
			draw_texture(SELECTION_RING, feet - SELECTION_RING.get_size() / 2.0)
	if _marker_left > 0.0:
		var pos := to_local(_marker).round() - Vector2(8, 12)
		var marker := MOVE_BLUE if multiplayer.get_unique_id() == 1 else MOVE_RED
		var frame := floori(Time.get_ticks_msec() / 140.0) % 3
		var source := Rect2(Vector2(frame * MARKER_SIZE.x, 0), MARKER_SIZE)
		draw_texture_rect_region(marker, Rect2(pos, MARKER_SIZE), source)
