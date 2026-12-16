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
	step("filter for the bomb")
	for character in "crab":
		await _key(KEY_BACKSPACE)
	await _type("bomb")
	if studio.assets.item_count != 1 or studio.preview_title.text != "Bomb throw":
		done(false)
		return
	await snapshot("projectile-asset")
	await click(STUDIO + "/Margin/Rows/Header/Back")
	var admin := current_scene.get_node(ADMIN_PAGE) as Control
	done(admin.is_visible_in_tree() and not studio.is_visible_in_tree())


func _check_sword(studio: AssetStudio) -> bool:
	step("preview sword directions")
	var direction_path := STUDIO + "/Margin/Rows/Body/Preview/Direction"
	for direction in ["Left", "Right", "Up"]:
		await click(direction_path)
		await tap_key(KEY_DOWN)
		await tap_key(KEY_ENTER)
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


func _type(value: String) -> void:
	for index in value.length():
		var code := value.unicode_at(index)
		await _key(code - 32, code)


func _key(code: Key, unicode := 0) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.unicode = unicode
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await process_frame
