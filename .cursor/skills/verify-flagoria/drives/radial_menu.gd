## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11
## Mounts a shared ring over a live match before a player-facing opener exists.

const RADIAL := preload("res://Scripts/ui/radial_menu.gd")

var _confirmed := -1
var _dismissals := 0


func run() -> void:
	if not await start_game():
		return
	await snapshot("match-before")
	var radial := RADIAL.new()
	current_scene.add_child(radial)
	var entries: Array[RadialMenu.Entry] = [
		RadialMenu.Entry.new(
			"Tower", RoundHudStyle.texture("pick_tower_normal"), "Watch over nearby ground."
		),
		RadialMenu.Entry.new(
			"Castle", RoundHudStyle.texture("pick_castle_normal"), "Claim nearby land."
		),
		RadialMenu.Entry.new(
			"Guard", RoundHudStyle.texture("pick_guard_normal"), "Defend the area."
		),
		RadialMenu.Entry.new(
			"Barracks",
			RoundHudStyle.texture("pick_barracks_normal"),
			"Train soldiers at the gate.",
			"20 wood   10 stone"
		),
		RadialMenu.Entry.new("Mine", RoundHudStyle.texture("pick_mine_normal"), "Produce stone."),
		RadialMenu.Entry.new(
			"Sawmill", RoundHudStyle.texture("pick_sawmill_normal"), "Produce wood."
		),
	]
	radial.confirmed.connect(func(index: int) -> void: _confirmed = index)
	radial.dismissed.connect(func() -> void: _dismissals += 1)
	var hint := "Single tap explains — double tap builds"

	step("explain and block match input")
	radial.open(entries, hint, true, -PI / 3.0)
	var option := root.get_final_transform() * radial.option_position(3)
	await _point(option, false)
	var wheel: ToolWheel = current_scene.get_node("CanvasLayer1/ToolWheel")
	await tap_key(KEY_3)
	if (
		not radial.visible
		or radial.highlighted != 3
		or _confirmed != -1
		or wheel.tool != ToolWheel.Tool.SWORD
	):
		done(false)
		return
	var before := hero().position
	await hold("ui_right", 8)
	if not hero().position.is_equal_approx(before):
		done(false)
		return
	await snapshot("open-explanation")

	step("double tap confirms once")
	await _point(option, false)
	await _point(option, false)
	if radial.visible or _confirmed != 3:
		done(false)
		return

	step("dismiss without sending the click to the HUD")
	radial.open(entries, hint)
	await click(MENU_BUTTON)
	if radial.visible or _dismissals != 1 or current_scene.get_node(MENU_PANEL).visible:
		done(false)
		return

	step("mouse selects and escape cancels")
	radial.open(entries, hint)
	await _point(root.get_final_transform() * radial.option_position(2), true)
	if radial.highlighted != 2 or not radial.visible:
		done(false)
		return
	await tap_key(KEY_ESCAPE)
	done(not radial.visible and _dismissals == 2)


func _point(at: Vector2, mouse: bool) -> void:
	for pressed in [true, false]:
		if mouse:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = pressed
			event.position = at
			event.global_position = at
			Input.parse_input_event(event)
		else:
			var event := InputEventScreenTouch.new()
			event.index = 1
			event.pressed = pressed
			event.position = at
			Input.parse_input_event(event)
		await process_frame
