class_name SoldierCommand
extends Node2D
## Local Command input and ground overlays. SoldierRequests owns simulation.

signal scope_changed

const NO_POINTER := -1
const MOUSE := -2
const SELECTION_RING := preload("res://art/soldiers/selection_ring.png")
const MOVE_BLUE := preload("res://art/soldiers/move_marker.png")
const MOVE_RED := preload("res://art/soldiers/move_marker_red.png")
const MARKER_SIZE := Vector2(16, 16)
const REPLICATION_WAIT_MS := 3000
const TOUCH_HIT_PADDING := 8.0

var _selected_name := ""
var _selection_until := 0
var _all_selected := true
var _strip_open := false
var _aim_names := PackedStringArray()
var _aim_expected := 0
var _map_pointer := NO_POINTER
var _map_down := Vector2.ZERO
var _map_dragged := false
var _ordered := PackedStringArray()
var _marker := Vector2.ZERO
var _marker_left := 0.0
var _saw_move := false
var _move_mode: SoldierMoveMode
var _map_company: Soldier
var _request_sequence := 0
var _pending_sequence := 0
var _pending_target := Vector2.ZERO
var _pending_names := PackedStringArray()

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
	return _count(formation_names())


func selected_count() -> int:
	return _count(selected_names())


func selected_names() -> PackedStringArray:
	var owned := formation_names()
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
	_selection_until = 0
	_all_selected = true
	scope_changed.emit()


func cycle_selection(step: int) -> void:
	var names := formation_names()
	if names.is_empty():
		return
	var index := names.find(_selected_name) + 1
	var next := posmod(index + step, names.size() + 1)
	if next == 0:
		select_all()
	else:
		_select_company(names[next - 1])


func split_source() -> Soldier:
	var source: Soldier
	for unit_name in selected_names():
		var unit := _unit(unit_name)
		if source == null or unit.member_count() > source.member_count():
			source = unit
	return source


func choose_order(order: String) -> void:
	var names := selected_names()
	if names.is_empty() or not _can_play():
		return
	cancel_map_order()
	if order in ["follow", "hold"]:
		_send_move(Vector2.ZERO, names, order)
		return
	var action := "Defend" if order == "guard" else "Focus attack"
	var target := "a point" if order == "guard" else "an enemy"
	var prompt := "%s with %d of %d · Tap %s" % [action, _count(names), owned_count(), target]
	_arm(order, prompt, names)


func detach_to_defend(count: int, expected: int) -> void:
	var source := split_source()
	if source == null or source.member_count() != expected or not _can_play():
		return
	cancel_map_order()
	var prompt := "Tap where %d will defend" % count
	_arm("guard", prompt, PackedStringArray([str(source.name)]), count, expected)


func _arm(
	order: String, prompt: String, names: PackedStringArray, count := 0, expected := 0
) -> void:
	if not is_instance_valid(_move_mode):
		_move_mode = SoldierMoveMode.new()
		_move_mode.name = SoldierMoveMode.NODE_NAME
		_move_mode.hud_at = _on_hud
		_move_mode.hold_here = choose_order.bind("hold")
		_hud.get_parent().add_child(_move_mode)
		tree_exiting.connect(_move_mode.queue_free)
	_aim_names = names
	_aim_expected = expected
	_move_mode.send_destination = _send_aimed.bind(count, expected)
	_move_mode.arm(order, prompt, count == 0)


func cancel_map_order() -> void:
	if is_instance_valid(_move_mode):
		_move_mode.cancel()
	_pending_sequence = 0


func is_aiming() -> bool:
	return is_instance_valid(_move_mode) and _move_mode.active


func formation_names() -> PackedStringArray:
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


func _aim_is_current() -> bool:
	var names := selected_names()
	if _aim_expected == 0:
		return names == _aim_names
	var source_name := _aim_names[0]
	return source_name in names and _unit(source_name).member_count() == _aim_expected


func _send_aimed(at: Vector2, order: String, count: int, expected: int) -> bool:
	if not _can_play() or not _aim_is_current() or _pending_sequence != 0:
		return false
	return _send_move(
		get_canvas_transform().affine_inverse() * at, _aim_names, order, count, expected
	)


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


func _can_select() -> bool:
	return _can_play() and not is_aiming()


func _process(delta: float) -> void:
	if _player.health.is_dead():
		_selected_name = ""
		_all_selected = false
		_selection_until = 0
	if _selection_until != 0:
		if not selected_names().is_empty():
			_selection_until = 0
			scope_changed.emit()
		elif Time.get_ticks_msec() >= _selection_until:
			_selection_until = 0
	if is_aiming() and (not _can_play() or (_pending_sequence == 0 and not _aim_is_current())):
		cancel_map_order()
	if (
		_pending_sequence == 0
		and _selection_until == 0
		and not _selected_name.is_empty()
		and selected_names().is_empty()
	):
		_selected_name = ""
		scope_changed.emit()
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
	if not _can_select() or _on_hud(pos):
		return
	var target := get_canvas_transform().affine_inverse() * pos
	var padding := (
		TOUCH_HIT_PADDING / get_canvas_transform().x.length() if pointer != MOUSE else 0.0
	)
	_map_company = _company_at(target, padding)
	if _map_company == null:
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
		return
	if pointer != _map_pointer:
		return
	_map_pointer = NO_POINTER
	if pointer == MOUSE:
		get_viewport().set_input_as_handled()
	if (
		not _can_select()
		or _map_dragged
		or pos.distance_to(_map_down) > AttackAim.TOUCH_DEAD_ZONE
		or _on_hud(pos)
	):
		return
	if _selectable(_map_company):
		_select_company(str(_map_company.name))


func _select_company(formation_name: String) -> void:
	cancel_map_order()
	_selection_until = 0
	_selected_name = formation_name
	_all_selected = false
	scope_changed.emit()


func _selectable(unit: Soldier) -> bool:
	return (
		is_instance_valid(unit)
		and not unit.is_queued_for_deletion()
		and unit.is_owned_alive(multiplayer.get_unique_id())
		and unit.is_visible_in_tree()
	)


func _company_at(at: Vector2, padding: float) -> Soldier:
	var picked: Soldier
	var nearest: Soldier
	var nearest_distance := INF
	for unit: Soldier in _requests.soldiers():
		if not _selectable(unit):
			continue
		if unit.map_hit(at):
			if picked == null or unit.global_position.y > picked.global_position.y:
				picked = unit
		elif padding > 0.0 and unit.map_hit(at, padding):
			var distance := unit.global_position.distance_squared_to(at)
			if distance < nearest_distance:
				nearest = unit
				nearest_distance = distance
	return picked if picked != null else nearest


func _on_hud(pos: Vector2) -> bool:
	return _zoom != null and _zoom.starts_on_hud(pos)


func _send_move(
	target: Vector2, names: PackedStringArray, order: String, send_count := 0, expected_count := 0
) -> bool:
	var aimed := order not in ["follow", "hold"]
	if multiplayer.is_server():
		var recipient := _requests.host_order(
			multiplayer.get_unique_id(), names, target, order, send_count, expected_count
		)
		if recipient == null:
			return false
		if aimed:
			var formation_name := str(recipient.name) if send_count > 0 else ""
			_accept_aim(target, names, formation_name)
		return true
	if not aimed:
		_requests.request_move.rpc_id(1, names, target, order)
		return true
	_request_sequence += 1
	_pending_sequence = _request_sequence
	_pending_target = target
	_pending_names = names.duplicate()
	_requests.request_move.rpc_id(
		1, names, target, order, _pending_sequence, send_count, expected_count
	)
	return false


func _map_order_result(sequence: int, accepted: bool, formation_name: String) -> void:
	if sequence != _pending_sequence:
		return
	_pending_sequence = 0
	if accepted and not _player.health.is_dead() and is_aiming():
		_move_mode.complete_destination()
		_accept_aim(_pending_target, _pending_names, formation_name)


func _accept_aim(target: Vector2, names: PackedStringArray, formation_name: String) -> void:
	if formation_name.is_empty():
		_show_marker(target, names)
		return
	_selected_name = formation_name
	_all_selected = false
	# Replication may deliver the spawned detachment after the acknowledgement.
	if selected_names().is_empty():
		_selection_until = Time.get_ticks_msec() + REPLICATION_WAIT_MS
	else:
		scope_changed.emit()
	_show_marker(target, PackedStringArray([formation_name]))


func _show_marker(target: Vector2, names: PackedStringArray) -> void:
	_ordered = names.duplicate()
	_marker = target
	_marker_left = Tuning.value(&"command.marker_seconds")
	_saw_move = false


func _draw() -> void:
	var shown := _aim_names if is_aiming() else selected_names()
	if not _strip_open and not is_aiming() and _all_selected:
		shown = PackedStringArray()
	var zoom := get_canvas_transform().x.length()
	var ring_size := (
		SELECTION_RING.get_size() * maxf(1.0, 32.0 / (zoom * SELECTION_RING.get_width()))
	)
	for unit_name in shown:
		var unit := _unit(unit_name)
		if unit != null and unit.visible:
			var feet := to_local(unit.global_position).round()
			draw_texture_rect(SELECTION_RING, Rect2(feet - ring_size / 2.0, ring_size), false)
	if _marker_left > 0.0:
		var marker := MOVE_BLUE if multiplayer.get_unique_id() == 1 else MOVE_RED
		var size := MARKER_SIZE * maxf(1.0, 18.0 / (zoom * MARKER_SIZE.x))
		var pos := to_local(_marker).round() - size * Vector2(0.5, 0.75)
		var frame := floori(Time.get_ticks_msec() / 140.0) % 3
		var source := Rect2(Vector2(frame * MARKER_SIZE.x, 0), MARKER_SIZE)
		draw_texture_rect_region(marker, Rect2(pos, size), source)
