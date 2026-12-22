extends RefCounted
## A quick button tap or drag sweeps on release. A steady hold switches to
## chopping nearby trees and keeps that gesture until the action is released.

const HOLD_DELAY := 0.25

var touch := -1
var dragging := false
var start := Vector2.ZERO
var end := Vector2.ZERO
var _press := Vector2.ZERO
var _hold_time := 0.0
var _key := false
var _mouse := false


func cancel() -> void:
	touch = -1
	dragging = false
	_hold_time = 0.0
	_key = false
	_mouse = false


func held(host, delta: float) -> bool:
	if not _enabled(host):
		cancel()
		return false
	if _key or _mouse or (touch != -1 and not dragging):
		_hold_time += delta
	else:
		_hold_time = 0.0
	return _hold_time >= HOLD_DELAY


func handle(host, event: InputEvent) -> void:
	if not _enabled(host):
		cancel()
		return
	if event.is_action("attack") and not event.is_echo():
		_key = event.is_pressed()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			_mouse = false
	elif event is InputEventScreenTouch:
		_touch(host, event)
	elif event is InputEventScreenDrag and event.index == touch and _hold_time < HOLD_DELAY:
		end = event.position
		dragging = dragging or _press.distance_to(end) > Interaction.DRAG_START


func handle_mouse_press(host, event: InputEvent) -> void:
	if (
		event is InputEventMouseButton
		and event.button_index == MOUSE_BUTTON_LEFT
		and event.pressed
		and event.device != InputEvent.DEVICE_ID_EMULATION
		and _enabled(host)
		and not host.touch_on_hud(event.position)
	):
		_mouse = true


func _enabled(host) -> bool:
	if (
		host.mode != Interaction.Mode.INTERACT
		or host.build.tool != BuildPlacement.Tool.CUT
		or host.player == null
		or Interaction.player_dead(host.player)
		or HudLayoutVisual.blocks_hud_actions()
	):
		return false
	var menu: Node = host.get_node_or_null(AttackAim.MENU_PATH)
	var map: Node = host.get_tree().get_first_node_in_group(ParchmentMap.GROUP)
	return (menu == null or not menu.is_open()) and (map == null or not map.is_open())


func _touch(host, event: InputEventScreenTouch) -> void:
	if event.pressed:
		if touch != -1 and event.index != touch:
			var stick: Node2D = host.get_node_or_null(AttackAim.MOVE_STICK_PATH)
			if (
				stick == null
				or event.position.distance_to(stick.global_position) > stick.start_reach()
			):
				cancel()
			return
		var button = host.get_tree().get_first_node_in_group(AttackAim.ATTACK_BUTTON_GROUP)
		if (
			touch == -1
			and button != null
			and button.is_visible_in_tree()
			and button.hits(event.position)
		):
			touch = event.index
			start = button.aim_center()
			end = event.position
			_press = end
		return
	if event.index != touch:
		return
	if not event.canceled and _hold_time < HOLD_DELAY:
		end = event.position
		dragging = dragging or start.distance_to(end) > Interaction.DRAG_START
		if dragging:
			host._release_drag()
		else:
			host._release_tap()
	touch = -1
	dragging = false
	_hold_time = 0.0
