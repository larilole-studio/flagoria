extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const STUDIO := "CanvasLayer1/InGameMenu/AssetStudio"
const BROWSER := STUDIO + "/Margin/Rows/Body/Browser"


func run() -> void:
	if not await start_game():
		return
	step("open the Admin studio")
	await click(MENU_BUTTON)
	await click(ADMIN_BUTTON)
	await click(ADMIN_PAGE + "/AssetStudio")
	var studio := current_scene.get_node(STUDIO) as AssetStudio
	if not studio.is_visible_in_tree() or studio.preview_title.text != "Hero sword":
		done(false)
		return
	await snapshot("hero-asset")
	if not await _check_sword(studio):
		done(false)
		return
	step("filter for a mob")
	await click(BROWSER + "/Filter")
	await _type("crab")
	if studio.assets.item_count != 1 or studio.preview_title.text != "Crab":
		done(false)
		return
	await snapshot("mob-asset")
	if not await _check_mob(studio):
		done(false)
		return
	var projectile_ok := await _check_projectiles(studio)
	await click(STUDIO + "/Margin/Rows/Header/Back")
	var admin := current_scene.get_node(ADMIN_PAGE) as Control
	done(projectile_ok and admin.is_visible_in_tree() and not studio.is_visible_in_tree())


func _check_sword(studio: AssetStudio) -> bool:
	step("preview sword directions")
	var direction_path := STUDIO + "/Margin/Rows/Body/Preview/Directions/"
	for direction in ["Down", "Left", "Right", "Up"]:
		await click(direction_path + direction)
		if studio.hero.player.current_animation != "attack" + direction:
			printerr("asset studio: expected sword direction ", direction)
			return false
	step("step through a sword swing")
	var slider := studio.timeline.position_slider as HSlider
	await click(STUDIO + "/Margin/Rows/Timeline/Step")
	if slider.value <= 0.0 or not studio.hero.weapon.visible:
		return false
	await snapshot("sword-hit-window")
	for index in 12:
		await click(STUDIO + "/Margin/Rows/Timeline/Step")
	if not is_equal_approx(slider.value, 0.2) or studio.hero.weapon.visible:
		return false
	await snapshot("sword-finished")
	return true


func _check_mob(studio: AssetStudio) -> bool:
	var slider := studio.timeline.position_slider as HSlider
	if not is_equal_approx(slider.max_value, 0.6):
		return false
	step("preview a spitter release and recovery")
	await _filter_for("spitter")
	if studio.preview_title.text != "Spitter" or not is_equal_approx(slider.max_value, 1.8):
		return false
	await snapshot("spitter-preview-wind-up")
	await _click_at(to_window(slider, slider.size * Vector2(0.75, 0.5)))
	if studio.mob_controls.phase.text != "Recovery":
		return false
	await snapshot("spitter-preview-recovery")
	step("edit the draft wind-up")
	var field := studio.mob_controls.windup as SpinBox
	await _click_at(to_window(field, Vector2(field.size.x - 5.0, field.size.y * 0.25)))
	if not is_equal_approx(slider.max_value, 1.81):
		printerr("asset studio: expected a 1.81 s draft, got ", slider.max_value)
		return false
	await snapshot("spitter-preview-edited")
	return true


func _check_projectiles(studio: AssetStudio) -> bool:
	var slider := studio.timeline.position_slider as HSlider
	step("scrub bomb flight, fuse and blast")
	await _filter_for("bomb")
	if studio.preview_title.text != "Bomb throw" or not is_equal_approx(slider.max_value, 1.58):
		return false
	var field := studio.projectile_controls.distance as SpinBox
	var increment := to_window(field, Vector2(field.size.x - 5.0, field.size.y * 0.25))
	for count in 12:
		await _click_at(increment)
	if not is_equal_approx(studio.projectile_stage.travel_seconds, 0.33):
		printerr("asset studio: expected 0.33 s bomb travel")
		return false
	await _seek_projectile(slider, 0.12, "projectile-asset")
	await _seek_projectile(slider, 0.58, "projectile-fuse")
	await _seek_projectile(slider, 0.9, "projectile-blast")
	step("scrub a spitter shot and tower bolt")
	await _filter_for("spitter shot")
	if studio.preview_title.text != "Spitter shot" or absf(slider.max_value - 1.34) > 0.005:
		return false
	await _seek_projectile(slider, 0.93, "projectile-spit-impact")
	await _filter_for("tower")
	if studio.preview_title.text != "Tower bolt" or not is_equal_approx(slider.max_value, 0.76):
		return false
	await _seek_projectile(slider, 0.93, "projectile-bolt-impact")
	return true


func _seek_projectile(slider: HSlider, fraction: float, label: String) -> void:
	await _click_at(to_window(slider, slider.size * Vector2(fraction, 0.5)))
	await snapshot(label)


func _click_at(position: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame


func _filter_for(value: String) -> void:
	await click(BROWSER + "/Filter")
	await _key(KEY_A, 0, true)
	await _type(value)


func _type(value: String) -> void:
	for index in value.length():
		var code := value.unicode_at(index)
		await _key(code - 32, code)


func _key(code: Key, unicode := 0, ctrl := false) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.unicode = unicode
	key.ctrl_pressed = ctrl
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await process_frame
