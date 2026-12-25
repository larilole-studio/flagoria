extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --display --seed 49
## Worlds list inset, action layout and touch scroll at landscape sizes.

const WORLDS := "CanvasLayer2/MainMenu/RootLayout/Controls/WorldsButton"
const WORLDS_CONTENT := "CanvasLayer2/WorldsPanel/Margin/VBox"
const SCROLL := WORLDS_CONTENT + "/Body/ListInset/Scroll"
const LIST := SCROLL + "/List"
const SAVE_COUNT := 16
const WORLDS_ACTIONS := WORLDS_CONTENT + "/Body/Actions"
const WORLDS_BACK := WORLDS_ACTIONS + "/Back"


func run() -> void:
	if not await _seed_saves():
		done(false)
		return
	if change_scene_to_file(MAIN) != OK:
		done(false)
		return
	if not await wait_until(
		func() -> bool: return current_scene != null and current_scene.has_node(WORLDS),
		START_TIMEOUT_S
	):
		done(false)
		return
	for spec in [
		{"name": "desktop", "size": Vector2i(1920, 1080)},
		{"name": "landscape", "size": Vector2i(2400, 1080)},
		{"name": "compact-landscape", "size": Vector2i(960, 540)},
	]:
		step("scroll-%s" % spec["name"])
		if not await _capture_scroll(spec["name"], spec["size"]):
			done(false)
			return
	step("new-world")
	await click(WORLDS)
	await click(WORLDS_ACTIONS + "/NewWorld")
	if not await wait_until(func() -> bool: return hero() != null, START_TIMEOUT_S):
		done(false)
		return
	if current_scene.world_params.altitude_seed != 49:
		printerr("worlds_list_scroll drive: New world changed the supplied seed")
		done(false)
		return
	await snapshot("new-world")
	done(true)


func _seed_saves() -> bool:
	DirAccess.make_dir_recursive_absolute(MapSave.SAVE_DIR)
	for i in SAVE_COUNT:
		var params := MapGenParams.make_defaults()
		params.altitude_seed = 5000 + i
		params.moisture_seed = 5001 + i
		params.temperature_seed = 5002 + i
		params.items_seed = 5003 + i
		params.biome_seed = 5004 + i
		var saved := MapSave.save_world(WorldSave.new(params), "drive-scroll-%02d" % i)
		if saved["error"] != "":
			printerr("worlds_list_scroll drive: save %s" % saved["error"])
			return false
	await process_frame
	return true


func _capture_scroll(label: String, size: Vector2i) -> bool:
	if current_scene.has_node(SCROLL) and current_scene.get_node(SCROLL).is_visible_in_tree():
		await click(WORLDS_BACK)
		await process_frame
	root.size = size
	var vp: Viewport = current_scene.get_viewport()
	vp.size = size
	await process_frame
	await process_frame
	await click(WORLDS)
	var scroll: ScrollContainer = current_scene.get_node(SCROLL)
	if not await wait_until(func() -> bool: return scroll.is_visible_in_tree(), 5.0):
		printerr("worlds_list_scroll drive: scroll box not visible")
		return false
	var list: ItemList = current_scene.get_node(LIST)
	if list.item_count < SAVE_COUNT:
		printerr("worlds_list_scroll drive: %d rows" % list.item_count)
		return false
	var clip_top := to_window(scroll, Vector2.ZERO).y
	var clip_bottom := to_window(scroll, scroll.size).y
	var bottom_gap := root.size.y - clip_bottom
	print(
		"worlds list %s (%s): top %.0f, bottom %.0f px" % [label, root.size, clip_top, bottom_gap]
	)
	if (
		root.size != size
		or bottom_gap < size.y / 6.0
		or absf(clip_top - bottom_gap) > size.y * 0.03
	):
		printerr("worlds_list_scroll drive: the list does not have a matching bottom inset")
		return false
	await snapshot("%s-top" % label)
	if not _check_actions(label, clip_top, clip_bottom):
		return false
	var selected := await _select_last_save(label, scroll, list, clip_top, clip_bottom)
	await click(WORLDS_BACK)
	return selected


func _check_actions(label: String, clip_top: float, clip_bottom: float) -> bool:
	var actions: Control = current_scene.get_node(WORLDS_ACTIONS)
	var load_button: Button = actions.get_node("Load")
	var back_button: Button = actions.get_node("Back")
	var top := to_window(load_button, Vector2.ZERO).y
	var bottom := to_window(back_button, back_button.size).y
	print("worlds actions %s: top %.0f, bottom %.0f px" % [label, top, root.size.y - bottom])
	if absf(top - clip_top) > 2.0 or absf(bottom - clip_bottom) > 2.0:
		printerr("worlds_list_scroll drive: actions do not share the list inset at %s" % label)
		return false
	var content: Control = current_scene.get_node(WORLDS_CONTENT)
	var leading := to_window(content, Vector2.ZERO)
	var trailing := Vector2(root.size) - to_window(content, content.size)
	if minf(minf(leading.x, leading.y), minf(trailing.x, trailing.y)) < root.size.y * 0.04:
		printerr("worlds_list_scroll drive: Worlds has insufficient outer margin at %s" % label)
		return false
	var previous_bottom := top
	for button: Button in actions.get_children():
		var button_top := to_window(button, Vector2.ZERO).y
		var button_bottom := to_window(button, button.size).y
		if (
			not button.is_visible_in_tree()
			or button_top < previous_bottom
			or button_bottom > clip_bottom + 2.0
			or button_bottom - button_top < 40.0
		):
			printerr(
				(
					"worlds_list_scroll drive: %s does not fit as a tap target at %s"
					% [button.name, label]
				)
			)
			return false
		previous_bottom = button_bottom
	return true


func _select_last_save(
	label: String, scroll: ScrollContainer, list: ItemList, clip_top: float, clip_bottom: float
) -> bool:
	var scrollbar := scroll.get_v_scroll_bar()
	var end := int(scrollbar.max_value - scrollbar.page)
	for _drag in 12:
		if scroll.scroll_vertical >= end - 1 or not await _drag_scroll(scroll):
			break
	if end <= 0 or scroll.scroll_vertical < end - 1:
		printerr("worlds_list_scroll drive: drag did not reach the end at %s" % label)
		return false
	var pick := list.item_count - 1
	var rect := list.get_item_rect(pick)
	if to_window(list, rect.position).y < clip_top or to_window(list, rect.end).y > clip_bottom:
		printerr("worlds_list_scroll drive: the last save is clipped at %s" % label)
		return false
	var at := to_window(list, rect.position + rect.size * 0.5)
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	await process_frame
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await process_frame
	if not list.get_selected_items().has(pick):
		printerr("worlds_list_scroll drive: tap did not select row %d at %s" % [pick, label])
		return false
	await snapshot("%s-last-save" % label)
	return true


func _drag_scroll(scroll: ScrollContainer) -> bool:
	var before := scroll.scroll_vertical
	var start := to_window(scroll, Vector2(scroll.size.x * 0.5, scroll.size.y * 0.8))
	var end := to_window(scroll, Vector2(scroll.size.x * 0.5, scroll.size.y * 0.2))
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = start
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	var prev := start
	for i in range(1, 12):
		var pos := start.lerp(end, float(i) / 11.0)
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = pos
		drag.relative = pos - prev
		prev = pos
		Input.parse_input_event(drag)
		await process_frame
	touch.pressed = false
	touch.position = end
	Input.parse_input_event(touch)
	await process_frame
	return scroll.scroll_vertical > before
