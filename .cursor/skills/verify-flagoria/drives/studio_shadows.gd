extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const STUDIO := "CanvasLayer1/InGameMenu/AssetStudio/Margin/Rows"
const ANCHORS := "res://data/shadows/anchors.json"
const CASTLE_SHADOW := "res://art/structures/castle_a_blue_shadow.png"


func run() -> void:
	if not await start_game():
		return
	await click(MENU_BUTTON)
	await click(ADMIN_BUTTON)
	await click(ADMIN_PAGE + "/AssetStudio")
	var tabs := current_scene.get_node(STUDIO + "/Navigation/Tabs") as TabBar
	var tab := to_window(tabs, tabs.get_tab_rect(1).get_center())
	await _mouse_button(tab, true)
	await _mouse_button(tab, false)
	var editor = current_scene.get_node(STUDIO + "/Shadows")
	if not await wait_until(func() -> bool: return editor.anchor_position() != Vector2.ZERO, 5.0):
		done(false)
		return
	step("inspect the original castle anchor in daylight and at night")
	var stage: Control = editor.stage
	var start := to_window(stage, editor.anchor_position())
	var before: int = editor.row
	var original := [FileAccess.get_sha256(ANCHORS), FileAccess.get_sha256(CASTLE_SHADOW)]
	var save := editor.get_node("Actions/Save") as Button
	await snapshot("castle-original-anchor")
	step("drag the castle anchor up and compare both shadow previews")
	await _drag_line(start, start - Vector2(0, 40))
	if not await wait_until(func() -> bool: return not save.disabled, 5.0) or editor.row >= before:
		done(false)
		return
	await snapshot("castle-adjusted-anchor")
	step("save the new anchor and confirm the generator sees no drift")
	await click(STUDIO + "/Shadows/Actions/Save")
	if not await wait_until(
		func() -> bool: return FileAccess.get_sha256(ANCHORS) != original[0], 5.0
	):
		done(false)
		return
	var python := "python" if OS.get_name() == "Windows" else "python3"
	var verified: bool = (
		FileAccess.get_sha256(CASTLE_SHADOW) != original[1]
		and OS.execute(python, ["tools/art/generate_shadows.py", "--check"]) == 0
	)
	step("restore the original anchor and shadow through Studio")
	await _drag_line(to_window(stage, editor.anchor_position()), start)
	if editor.row != before or not await wait_until(func() -> bool: return not save.disabled, 5.0):
		done(false)
		return
	await click(STUDIO + "/Shadows/Actions/Save")
	var restored := await wait_until(
		func() -> bool: return FileAccess.get_sha256(ANCHORS) == original[0], 5.0
	)
	done(verified and restored and FileAccess.get_sha256(CASTLE_SHADOW) == original[1])


func _drag_line(from: Vector2, to: Vector2) -> void:
	await _mouse_button(from, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = to
	Input.parse_input_event(motion)
	await process_frame
	await _mouse_button(to, false)


func _mouse_button(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame
