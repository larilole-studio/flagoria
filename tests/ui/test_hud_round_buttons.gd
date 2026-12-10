extends "res://tests/helpers/test_helpers.gd"
## Buildings toggle, selected rings and tool changes.

const HudLayoutDump = preload("res://tools/hud_layout_dump.gd")

const RadialInput := preload("res://tests/helpers/radial_input.gd")


func _test_hud_round_buttons() -> int:
	## Buildings toggles its picker, and picked tools keep their rings.
	print("-- test_hud_round_buttons")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var menu: Node = scene.get_node("CanvasLayer2/MainMenu")
	menu.hide()
	menu.set_process_unhandled_input(false)
	scene.get_node("CanvasLayer1").show()
	var world = scene.get_node("World/worldMap")
	scene.world_params = _spawn_params(42, 0.003)
	world.apply_map_params(scene.world_params)
	await process_frame
	scene.add_player(scene.multiplayer.get_unique_id())
	await process_frame
	await process_frame
	var buildings: Button = scene.get_node("CanvasLayer1/BuildingsButton")
	var picker: RadialMenu = scene.get_node(BuildPlacement.RADIAL_PATH)
	var interaction: Interaction = scene.get_node("World/Interaction")
	var wheel: ToolWheel = scene.get_node("CanvasLayer1/ToolWheel")
	if interaction.build.tool != BuildPlacement.Tool.CUT or picker.visible:
		printerr("FAIL hud_round_buttons: picker starts open")
		fail += 1
	var sword_face := _face(wheel.get_node("ToolButton") as Button, "normal")
	_tap_sequence(buildings.get_global_rect().get_center(), ["touch_down", "touch_up"])
	if not picker.visible or picker.option_count() != 10:
		printerr("FAIL hud_round_buttons: Buildings did not open the picker")
		fail += 1
	var plank := BuildToolRow.picker_tools().find(BuildPlacement.Tool.PLANK)
	RadialInput.tap(root, picker, plank, 1)
	if interaction.build.tool != BuildPlacement.Tool.CUT or picker.highlighted != plank:
		printerr("FAIL hud_round_buttons: a single tap did not explain Plank")
		fail += 1
	_tap_sequence(root.get_visible_rect().get_center(), ["touch_down", "touch_up"])
	if (
		buildings.button_pressed
		or picker.visible
		or interaction.build.tool != BuildPlacement.Tool.CUT
	):
		printerr("FAIL hud_round_buttons: outside tap did not dismiss")
		fail += 1
	_tap_sequence(buildings.get_global_rect().get_center(), ["touch_down", "touch_up"])
	RadialInput.tap(root, picker, plank)
	var before := interaction.mode
	var tool_button := wheel.get_node("ToolButton") as Button
	wheel.select(ToolWheel.Tool.CHOP)
	var chop_face := _face(tool_button, "normal")
	# Confirming Bridge already entered interact mode, so the mode stays interact.
	if (
		before != Interaction.Mode.INTERACT
		or interaction.mode != Interaction.Mode.INTERACT
		or chop_face == null
		or chop_face == sword_face
	):
		printerr("FAIL hud_round_buttons: chop did not switch to interact (%s)" % interaction.mode)
		fail += 1
	if interaction.build.tool != BuildPlacement.Tool.PLANK:
		printerr("FAIL hud_round_buttons: entering interact cleared the plank tool")
		fail += 1
	wheel.select(ToolWheel.Tool.SWORD)
	if (
		interaction.mode != Interaction.Mode.COMBAT
		or interaction.build.tool != BuildPlacement.Tool.CUT
		or _face(tool_button, "normal") != sword_face
		or sword_face.get_size() != Vector2(24, 24)
		or tool_button.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	):
		printerr(
			(
				"FAIL hud_round_buttons: leaving interact mode %s tool %s"
				% [interaction.mode, interaction.build.tool]
			)
		)
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_hud_round_buttons")
	return fail


func _test_build_picker_saved_layout_tap() -> int:
	print("-- test_build_picker_saved_layout_tap")
	var original_size := root.size
	var layout := root.get_node("HudLayout")
	var original_path: String = layout.save_path
	layout.save_path = "user://test_build_picker_saved_layout.cfg"
	layout.reset_to_defaults()
	await HudLayoutDump.resize(tree, Vector2i(3840, 1080))
	var scene := await HudLayoutDump.play_scene(tree)
	var hud: CanvasLayer = scene.get_node("CanvasLayer1")
	layout.edit_begin(hud)
	var placed: bool = (
		layout.try_place("buildings", 0.90, 0.40, 1.0, hud)
		and layout.try_place("map", 0.84, 0.40, 1.75, hud)
	)
	layout.save_to_disk()
	layout.edit_end()
	layout.forget_memory()
	layout.load_from_disk()
	hud.hide()
	await HudLayoutDump.resize(tree, Vector2i(2400, 1080))
	hud.show()
	await process_frame
	var buildings: Button = hud.get_node("BuildingsButton")
	var picker: RadialMenu = scene.get_node(BuildPlacement.RADIAL_PATH)
	var at := buildings.get_global_rect().get_center()
	_tap_sequence(at, ["touch_down", "touch_up"])
	await process_frame
	var visible_count := 0
	for i in picker.option_count():
		if root.get_visible_rect().has_point(picker.option_position(i)):
			visible_count += 1
	var opened := buildings.button_pressed and visible_count == 10
	_tap_sequence(at, ["touch_down", "touch_up"])
	await process_frame
	var closed := not buildings.button_pressed
	scene.queue_free()
	await process_frame
	layout.reset_to_defaults()
	layout.save_path = original_path
	layout.load_from_disk()
	await HudLayoutDump.resize(tree, original_size)
	if not (placed and opened and closed):
		printerr(
			(
				"FAIL build_picker_saved_layout_tap: setup %s, opened %s (%d in bounds), closed %s"
				% [placed, opened, visible_count, closed]
			)
		)
		return 1
	print("PASS test_build_picker_saved_layout_tap")
	return 0


func _test_compact_demolish_control() -> int:
	print("-- test_compact_demolish_control")
	var original_size := root.size
	await HudLayoutDump.resize(tree, Vector2i(960, 540))
	var scene := await HudLayoutDump.play_scene(tree)
	var buildings: Button = scene.get_node("CanvasLayer1/BuildingsButton")
	var picker: RadialMenu = scene.get_node(BuildPlacement.RADIAL_PATH)
	var interaction: Interaction = scene.get_node("World/Interaction")
	var demolish := BuildToolRow.picker_tools().find(BuildPlacement.Tool.DEMOLISH)
	var buildings_at := buildings.get_global_rect().get_center()
	var fail := 0
	# These offsets were inside the old 83 × 58 control at the base viewport scale.
	for offset: Vector2 in [Vector2(37, 0), Vector2(0, 22)]:
		_tap_sequence(buildings_at, ["touch_down", "touch_up"])
		_tap_sequence(picker.option_position(demolish) + offset, ["touch_down", "touch_up"])
		if picker.visible or interaction.build.tool != BuildPlacement.Tool.CUT:
			printerr("FAIL compact_demolish_control: old hit area still active at ", offset)
			fail += 1
			break
	if fail == 0:
		_tap_sequence(buildings_at, ["touch_down", "touch_up"])
		RadialInput.tap(root, picker, demolish, 1)
		if picker.visible or interaction.build.tool != BuildPlacement.Tool.DEMOLISH:
			printerr("FAIL compact_demolish_control: one tap did not arm Demolish")
			fail += 1
	scene.queue_free()
	await process_frame
	await HudLayoutDump.resize(tree, original_size)
	if fail == 0:
		print("PASS test_compact_demolish_control")
	return fail


func _face(button: Button, state: String) -> Texture2D:
	var box := button.get_theme_stylebox(state) as StyleBoxTexture
	return box.texture if box != null else null


func _test_hud_button_styles() -> int:
	print("-- test_hud_button_styles")
	var directory := "res://art/ui/hud_e4/"
	var ok := (
		RoundHudStyle.texture_directory() == directory
		and RoundHudStyle.button_filter() == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	)
	var stems := [
		"attack_idle",
		"build_normal",
		"map_normal",
		"menu_normal",
		"run_normal",
		"wheel_sword_normal",
		"joystick_base_normal",
		"joystick_knob_active",
		"attack_aim",
		"pick_plank_selected",
		"rotate_normal",
	]
	var sage := Color("#5F7160")
	for stem: String in stems:
		var path := directory + stem + ".png"
		if not ResourceLoader.exists(path, "Texture2D"):
			printerr("FAIL hud_button_styles: missing ", path)
			ok = false
			continue
		var image := RoundHudStyle.texture(stem).get_image()
		if not image.has_mipmaps():
			printerr("FAIL hud_button_styles: missing mipmaps for ", stem)
			ok = false
		var sample := image.get_size() / 2
		if stem == "build_normal":
			# Sample above the icon on the vertical centreline.
			sample.y = image.get_height() / 4
		if stem in ["build_normal", "joystick_base_normal"]:
			if not image.get_pixelv(sample).is_equal_approx(sage):
				printerr("FAIL hud_button_styles: wrong face colour for ", stem)
				ok = false
	for stem in ["heart_full", "log"]:
		var sticker := load(directory + stem + ".png") as Texture2D
		if (
			sticker == null
			or sticker.get_image().get_data() != RoundHudStyle.texture(stem).get_image().get_data()
		):
			printerr("FAIL hud_button_styles: wrong sticker for ", stem)
			ok = false
	if not ok:
		printerr("FAIL hud_button_styles: expected sage HUD textures and linear mipmap filtering")
	else:
		print("PASS test_hud_button_styles")
	return 0 if ok else 1
