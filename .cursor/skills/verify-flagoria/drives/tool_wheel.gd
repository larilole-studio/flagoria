extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11
## Phone-sized window: closed tool button, open ring, then chop selected.
## bin/launch.sh drives/tool_wheel.gd --seed 11 --display

const WHEEL := "CanvasLayer1/ToolWheel"
const PHONE := Vector2i(844, 390)


func run() -> void:
	# Exercise the touch handlers without synthesized mouse events.
	Input.emulate_mouse_from_touch = false
	if not await start_game():
		return
	var win := current_scene.get_window()
	win.size = PHONE
	await process_frame
	await process_frame
	var wheel: ToolWheel = current_scene.get_node(WHEEL)
	var button: Button = wheel.get_node("ToolButton")
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	if not await wait_until(func() -> bool: return button.size.y > 1.0, 2.0):
		_fail("tool button has no size")
		return
	print(
		(
			"tool wheel: window %s visible %s"
			% [win.size, current_scene.get_viewport().get_visible_rect().size]
		)
	)

	step("closed")
	if (
		not _selected(wheel, interaction, ToolWheel.Tool.SWORD)
		or not _icon_is(button, "wheel_sword")
	):
		_fail("wheel did not start closed with the sword icon")
		return
	await snapshot("tool-closed")

	var at := to_window(button, button.size * 0.5)
	step("first-tap")
	await _tap(at)
	if not _selected(wheel, interaction, ToolWheel.Tool.SWORD):
		_fail("expected sword after first tap, got %s" % ToolWheel.NAMES[wheel.tool])
		return

	step("hold")
	_touch(at, true)
	if (
		not await wait_until(func() -> bool: return wheel.is_open(), 2.0)
		or wheel.highlighted() != -1
		or not _centered(wheel)
	):
		_fail("hold did not open the centered ring with neutral highlight")
		return
	_touch(at, false)
	await process_frame
	if not _selected(wheel, interaction, ToolWheel.Tool.SWORD):
		_fail("expected sword after hold release, got %s" % ToolWheel.NAMES[wheel.tool])
		return

	step("drag-select")
	for tool in [ToolWheel.Tool.BOMB, ToolWheel.Tool.SWORD, ToolWheel.Tool.CHOP]:
		var direction: Vector2 = wheel.option_position(tool) - root.get_visible_rect().get_center()
		var offset := direction.normalized() * 24.0
		var target := at + root.get_final_transform().basis_xform(offset)
		_touch(at, true)
		await process_frame
		_drag(target)
		await process_frame
		var highlighted: bool = wheel.is_open() and wheel.highlighted() == tool
		if tool == ToolWheel.Tool.CHOP:
			var menu: Control = current_scene.get_node(MENU_BUTTON)
			var menu_at := to_window(menu, menu.size * 0.5)
			_touch(menu_at, true, 1)
			await process_frame
			_touch(menu_at, false, 1)
			var before := hero().position
			await hold("ui_right", 8)
			if (
				current_scene.get_node(MENU_PANEL).visible
				or not hero().position.is_equal_approx(before)
			):
				done(false)
				return
			await snapshot("tool-open")
		_touch(target, false)
		await process_frame
		if not highlighted or not _selected(wheel, interaction, tool):
			_fail("touch drag did not highlight and select %s" % ToolWheel.NAMES[tool])
			return
	if not _icon_is(button, "wheel_chop"):
		_fail("chop selection did not update the button icon")
		return
	await snapshot("tool-selected")

	step("swap")
	await _tap(at)
	if not _selected(wheel, interaction, ToolWheel.Tool.SWORD):
		_fail("expected sword after swap, got %s" % ToolWheel.NAMES[wheel.tool])
		return
	await _tap(at, Vector2(3, 0))
	if not _selected(wheel, interaction, ToolWheel.Tool.CHOP):
		_fail("expected chop after second swap, got %s" % ToolWheel.NAMES[wheel.tool])
		return
	done(true)


func _selected(wheel: ToolWheel, interaction: Interaction, tool: ToolWheel.Tool) -> bool:
	var mode := (
		Interaction.Mode.INTERACT if tool == ToolWheel.Tool.CHOP else Interaction.Mode.COMBAT
	)
	return (
		not wheel.is_open()
		and wheel.tool == tool
		and interaction.mode == mode
		and wheel.bomb_armed() == (tool == ToolWheel.Tool.BOMB)
	)


func _tap(at: Vector2, offset := Vector2.ZERO) -> void:
	_touch(at, true)
	_touch(at + offset, false)
	await process_frame


func _centered(wheel: ToolWheel) -> bool:
	var middle := (
		(
			wheel.option_position(ToolWheel.Tool.SWORD)
			+ wheel.option_position(ToolWheel.Tool.BOMB)
			+ wheel.option_position(ToolWheel.Tool.CHOP)
		)
		/ 3.0
	)
	return middle.is_equal_approx(root.get_visible_rect().get_center())


func _icon_is(button: Button, sprite: String) -> bool:
	var style := button.get_theme_stylebox("normal") as StyleBoxTexture
	return (
		style != null
		and (
			style.texture == RoundHudStyle.texture(sprite + "_normal")
			or style.texture == RoundHudStyle.texture(sprite + "_selected")
		)
	)


func _touch(at: Vector2, pressed: bool, index := 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	Input.parse_input_event(event)


func _drag(at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0
	event.position = at
	event.relative = Vector2(0, 8)
	Input.parse_input_event(event)
