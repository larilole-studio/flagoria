extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const STUDIO := "CanvasLayer1/InGameMenu/AssetStudio"
const SAVE := STUDIO + "/Margin/Rows/Header/Save"
const SWORD_SOURCE := "res://data/animations/hero_sword.tres"


func run() -> void:
	if not await start_game():
		return
	step("open the studio checkout controls")
	await click(MENU_BUTTON)
	await click(ADMIN_BUTTON)
	await click(ADMIN_PAGE + "/AssetStudio")
	var studio := current_scene.get_node(STUDIO) as AssetStudio
	if not studio.save.is_visible_in_tree():
		done(false)
		return

	step("save and reload a draft sword swing")
	await _step_duration(studio.swing_duration, true)
	await click(SAVE)
	var saved := _check_saved(studio, 0.21) and _only_source_changed(SWORD_SOURCE)
	if saved:
		await snapshot("checkout-saved")
	step("restore the original swing duration")
	await _step_duration(studio.swing_duration, false)
	await click(SAVE)
	done(
		(
			saved
			and _check_saved(studio, 0.20)
			and await _save_mob(studio)
			and await _save_bomb(studio)
		)
	)


func _check_saved(studio: AssetStudio, expected: float) -> bool:
	var library := (
		ResourceLoader.load(SWORD_SOURCE, "", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	)
	return (
		library != null
		and studio.save_status.text == "Saved and reloaded hero_sword.tres"
		and is_equal_approx(library.get_animation("attackDown").length, expected)
		and is_equal_approx(studio.timeline.position_slider.max_value, expected)
	)


func _save_mob(studio: AssetStudio) -> bool:
	step("save and reload a draft mob recovery time")
	await _click_at(to_window(studio.assets, studio.assets.get_item_rect(1).get_center()))
	if studio.preview_title.text != "Slime":
		return false
	var field := studio.mob_controls.recovery as SpinBox
	var source := MobCatalog.TIMING.resource_path
	await _step_duration(field, true)
	await click(SAVE)
	var timing := ResourceLoader.load(source, "", ResourceLoader.CACHE_MODE_IGNORE) as MobTiming
	var saved := (
		timing != null
		and is_equal_approx(timing.contact_pause, 0.61)
		and _only_source_changed(source)
	)
	if saved:
		await snapshot("checkout-mob-saved")
	await _step_duration(field, false)
	await click(SAVE)
	timing = ResourceLoader.load(source, "", ResourceLoader.CACHE_MODE_IGNORE) as MobTiming
	return saved and timing != null and is_equal_approx(timing.contact_pause, 0.6)


func _save_bomb(studio: AssetStudio) -> bool:
	step("save and reload a projectile draft")
	await click(STUDIO + "/Margin/Rows/Body/Browser/Filter")
	for letter in "bomb":
		var key := InputEventKey.new()
		key.keycode = letter.to_upper().unicode_at(0)
		key.unicode = letter.unicode_at(0)
		key.pressed = true
		Input.parse_input_event(key)
		await process_frame
		key = key.duplicate()
		key.pressed = false
		Input.parse_input_event(key)
		await process_frame
	if studio.preview_title.text != "Bomb throw":
		return false
	var controls = studio.projectile_controls
	var field := controls.fields.get_node("speed") as SpinBox
	var source := BombShot.TIMING.resource_path
	await _step_duration(field, true)
	await click(SAVE)
	var bomb := ResourceLoader.load(source, "", ResourceLoader.CACHE_MODE_IGNORE) as BombTiming
	var saved: bool = (
		bomb != null
		and is_equal_approx(bomb.speed, 401.0)
		and controls.draft == studio.projectile_stage.bomb
		and controls.draft != BombShot.TIMING
		and is_equal_approx(controls.draft.speed, 401.0)
		and _only_source_changed(source)
	)
	if saved:
		await snapshot("checkout-projectile-saved")
	await _step_duration(field, false)
	await click(SAVE)
	bomb = ResourceLoader.load(source, "", ResourceLoader.CACHE_MODE_IGNORE) as BombTiming
	return saved and bomb != null and is_equal_approx(bomb.speed, 400.0)


func _only_source_changed(source: String) -> bool:
	var output: Array = []
	var status := OS.execute("git", ["diff", "--name-only"], output, true)
	return status == 0 and str(output[0]).strip_edges() == source.trim_prefix("res://")


func _step_duration(field: SpinBox, increment: bool) -> void:
	var y := 0.25 if increment else 0.75
	await _click_at(to_window(field, Vector2(field.size.x - 5.0, field.size.y * y)))


func _click_at(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
