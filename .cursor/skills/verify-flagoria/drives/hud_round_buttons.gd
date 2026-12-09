extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49
## Checks the mirrored thumb controls and opens and closes the Buildings
## radial. Explains a building, picks Plank, opens parchment, and taps Run.
## bin/launch.sh drives/hud_round_buttons.gd --display --seed 49

const BUILDINGS := "CanvasLayer1/BuildingsButton"
const MAP_BUTTON := "CanvasLayer1/MapButton"
const RUN_BUTTON := "CanvasLayer1/RunButton"


func run() -> void:
	if not await start_game():
		return
	var parchment: ParchmentMap = current_scene.get_node("CanvasLayer1/ParchmentMap")
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var buildings := current_scene.get_node(BUILDINGS) as Button
	var radial: RadialMenu = current_scene.get_node(BuildPlacement.RADIAL_PATH)
	var ok := await wait_until(
		func() -> bool:
			return (
				buildings.size.x >= RoundHudStyle.HIT
				and not parchment.is_open()
				and not radial.visible
			),
		5.0
	)
	step("match-start")
	ok = (
		ok
		and _cluster_ok()
		and _disc_is(buildings, "build_normal")
		and _disc_is(current_scene.get_node(MAP_BUTTON), "map_normal")
		and _disc_is(current_scene.get_node(TOOL_BUTTON), "wheel_sword_normal")
	)
	await snapshot("match-start")
	print("hud round: start parchment %s tool %s" % [parchment.is_open(), interaction.build.tool])

	step("building-list")
	await click(BUILDINGS)
	ok = ok and radial.visible and radial.option_count() == 10
	await _choose_building(BuildPlacement.Tool.BARRACKS, 1)
	var barracks := BuildToolRow.picker_tools().find(BuildPlacement.Tool.BARRACKS)
	ok = ok and radial.highlighted == barracks and interaction.build.tool == BuildPlacement.Tool.CUT
	var before_open_move := hero().position
	await hold("ui_right", 8)
	ok = ok and hero().position.is_equal_approx(before_open_move)
	await snapshot("building-list")
	await click(MENU_BUTTON)
	ok = ok and not radial.visible and not current_scene.get_node(MENU_PANEL).visible
	await snapshot("building-dismissed")

	step("building-selected")
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.PLANK)
	ok = ok and interaction.build.tool == BuildPlacement.Tool.PLANK and not radial.visible
	await snapshot("building-selected")

	step("parchment")
	await click(MAP_BUTTON)
	ok = ok and await wait_until(func() -> bool: return parchment.is_open(), 2.0)
	await snapshot("parchment")
	await click("CanvasLayer1/ParchmentMap/CloseButton")
	ok = ok and not parchment.is_open()

	step("interact")
	var before := interaction.mode
	# Confirming Bridge already entered interact mode; the chop key keeps it there.
	await tap_key(KEY_3)
	var switched: bool = (
		before == Interaction.Mode.INTERACT
		and interaction.mode == Interaction.Mode.INTERACT
		and _disc_is(current_scene.get_node(TOOL_BUTTON), "wheel_chop_normal")
		and interaction.build.tool == BuildPlacement.Tool.PLANK
	)
	await snapshot("interact")
	await toggle_mode()
	var back: bool = (
		interaction.mode == Interaction.Mode.COMBAT
		and interaction.build.tool == BuildPlacement.Tool.CUT
		and _disc_is(current_scene.get_node(TOOL_BUTTON), "wheel_sword_normal")
	)
	print("hud round: mode switched %s back %s" % [switched, back])

	step("run")
	var run := current_scene.get_node(RUN_BUTTON) as Button
	await click(RUN_BUTTON)
	var ran: bool = run.running() and run.latched
	print("hud round: run latched %s" % ran)
	done(
		(
			ok
			and switched
			and back
			and ran
			and current_scene.get_node_or_null("CanvasLayer1/MapReopen") == null
		)
	)


func _cluster_ok() -> bool:
	var map_button := current_scene.get_node(MAP_BUTTON) as Button
	var buildings := current_scene.get_node(BUILDINGS) as Button
	var run := current_scene.get_node(RUN_BUTTON) as Button
	var attack := current_scene.get_node("CanvasLayer1/TouchScreenButton") as TouchScreenButton
	if not _round(map_button) or not _round(buildings):
		printerr("hud round: start buttons map %s buildings %s" % [map_button.size, buildings.size])
		return false
	if not _disc_is(run, "run_normal"):
		printerr("hud round: Run disc")
		return false
	var attack_rect := Rect2(attack.position, attack.texture_normal.get_size() * attack.scale)
	var run_rect := run.get_global_rect()
	if run_rect.intersects(attack_rect) or run_rect.size.x >= attack_rect.size.x:
		printerr("hud round: Run %s attack %s" % [run_rect, attack_rect])
		return false
	var menu := current_scene.get_node("CanvasLayer1/InGameMenu/MenuButton") as Button
	var menu_c := menu.get_global_rect().get_center()
	var map_c := map_button.get_global_rect().get_center()
	if not is_equal_approx(map_c.y, menu_c.y) or map_c.x >= menu_c.x:
		printerr("hud round: Map %s Menu %s" % [map_c, menu_c])
		return false
	var view := current_scene.get_viewport().get_visible_rect()
	var stick := current_scene.get_node("CanvasLayer1/player_joystick") as Node2D
	var stick_c := stick.global_position
	var attack_c := attack_rect.get_center()
	if (
		not is_equal_approx(attack_c.y, stick_c.y)
		or not is_equal_approx(view.end.x - attack_c.x, stick_c.x - view.position.x)
		or not is_equal_approx(attack_rect.size.x, stick.start_reach() * 2.0)
	):
		printerr("hud round: Joystick %s Attack %s" % [stick_c, attack_rect])
		return false
	var wheel_rect := (current_scene.get_node(TOOL_BUTTON) as Control).get_global_rect()
	var build_rect := buildings.get_global_rect()
	for rect in [run_rect, wheel_rect, build_rect]:
		var center: Vector2 = rect.get_center()
		if (
			not view.encloses(rect)
			or rect.intersects(attack_rect)
			or center.x <= view.get_center().x
			or center.distance_to(attack_c) > attack_rect.size.x * 1.5
		):
			printerr(
				"hud round: control %s outside the thumb cluster around %s" % [rect, attack_rect]
			)
			return false
		if rect != build_rect and center.x >= attack_c.x and center.y >= attack_c.y:
			printerr(
				"hud round: satellite %s must sit above or west of Attack %s" % [rect, attack_rect]
			)
			return false
	if (
		run_rect.intersects(wheel_rect)
		or build_rect.intersects(run_rect)
		or build_rect.intersects(wheel_rect)
		or build_rect.position.y <= menu.get_global_rect().end.y
	):
		printerr("hud round: overlapping cluster or Buildings on the top row")
		return false
	return true


func _disc_is(button: Button, stem: String) -> bool:
	var box := button.get_theme_stylebox("normal") as StyleBoxTexture
	return box != null and box.texture != null and box.texture == RoundHudStyle.texture(stem)


func _round(button: Button, hit := RoundHudStyle.HIT) -> bool:
	var box := button.get_theme_stylebox("normal") as StyleBoxTexture
	if box == null or box.texture == null:
		return false
	return absf(button.size.x - button.size.y) <= 1.0 and is_equal_approx(button.size.x, hit)
