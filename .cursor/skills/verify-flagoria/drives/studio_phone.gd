extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const PORTRAIT := Vector2i(1080, 1920)
const STUDIO := "CanvasLayer1/InGameMenu/AssetStudio"
const ROWS := STUDIO + "/Margin/Rows"
const TIMELINE := ROWS + "/Timeline"


func run() -> void:
	root.size = PORTRAIT
	if not await start_game():
		return
	step("open the Admin studio in portrait")
	await click(MENU_BUTTON)
	await click(ADMIN_BUTTON)
	await click(ADMIN_PAGE + "/AssetStudio")
	var studio := current_scene.get_node(STUDIO) as AssetStudio
	var browser := studio.assets.get_parent() as Control
	var preview := studio.stage.get_parent() as Control
	var viewport := root.get_visible_rect()
	if (
		viewport.size.y <= viewport.size.x
		or browser.get_global_rect().end.y > preview.get_global_rect().position.y
		or not studio.is_visible_in_tree()
		or studio.filter.has_focus()
	):
		printerr("studio phone: expected the browser above the preview with no filter focus")
		done(false)
		return

	step("select a mob, then the hero sword from the browser")
	await select_asset(studio.assets, 2)
	if studio.preview_title.text != "Crab" or not studio.timeline.visible:
		done(false)
		return
	await select_asset(studio.assets, 0)
	if studio.preview_title.text != "Hero sword" or not studio.timeline.visible:
		done(false)
		return
	for name in ["Play", "Step", "Loop", "Position", "Clock"]:
		var control := studio.timeline.get_node(NodePath(name)) as Control
		if not control.is_visible_in_tree() or not viewport.encloses(control.get_global_rect()):
			printerr("studio phone: timeline control is out of reach: ", name)
			done(false)
			return

	if not await scrub_sword(studio):
		done(false)
		return
	await click(ROWS + "/Header/Back")
	var admin := current_scene.get_node(ADMIN_PAGE) as Control
	done(admin.is_visible_in_tree() and not studio.is_visible_in_tree())


func scrub_sword(studio: AssetStudio) -> bool:
	step("play the sword on loop and interrupt it by dragging the playhead")
	await click(TIMELINE + "/Loop")
	await click(TIMELINE + "/Play")
	if studio.timeline.play.text != "Pause":
		return false
	var slider := studio.timeline.position_slider as HSlider
	var start := to_window(slider, Vector2(2.0, slider.size.y * 0.5))
	var middle := to_window(slider, slider.size * 0.5)
	var end := to_window(slider, Vector2(slider.size.x + 8.0, slider.size.y * 0.5))
	var emulate_mouse := Input.emulate_mouse_from_touch
	Input.emulate_mouse_from_touch = false
	send_touch(start, true)
	send_drag(start, middle)
	await process_frame
	if (
		not is_equal_approx(slider.value, 0.1)
		or studio.timeline.play.text != "Play"
		or not is_equal_approx(studio.hero.player.current_animation_position, 0.1)
		or not studio.hero.weapon.visible
	):
		printerr("studio phone: drag did not hold the sword at mid-swing")
		return false
	await snapshot("portrait-sword-mid-swing")
	send_drag(middle, end)
	send_touch(end, false)
	Input.emulate_mouse_from_touch = emulate_mouse
	await process_frame
	if not is_equal_approx(slider.value, 0.2) or studio.hero.weapon.visible:
		printerr("studio phone: drag outside the playhead did not reach the swing endpoint")
		return false
	await snapshot("portrait-sword-end")
	return true


func select_asset(assets: ItemList, index: int) -> void:
	var position := to_window(assets, assets.get_item_rect(index).get_center())
	send_touch(position, true)
	await process_frame
	send_touch(position, false)
	await process_frame


func send_touch(position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func send_drag(from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = to
	event.relative = to - from
	Input.parse_input_event(event)
	Input.flush_buffered_events()
