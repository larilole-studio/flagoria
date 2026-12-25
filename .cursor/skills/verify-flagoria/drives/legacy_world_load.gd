## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Put a legacy save in the normal user directory, then open it through Worlds.

const LIST := "CanvasLayer2/WorldsPanel/Margin/VBox/Body/ListInset/Scroll/List"
const LOAD := "CanvasLayer2/WorldsPanel/Margin/VBox/Body/Actions/Load"


func run() -> void:
	var fixture := "res://tests/fixtures/world_save_v3_legacy_state.json"
	DirAccess.make_dir_recursive_absolute(MapSave.SAVE_DIR)
	if DirAccess.copy_absolute(fixture, MapSave.path_for("Legacy settlement")) != OK:
		done(false)
		return
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, START_TIMEOUT_S):
		done(false)
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	step("worlds")
	await click(WORLDS_BUTTON)
	var list := current_scene.get_node_or_null(LIST) as ItemList
	if list == null or list.item_count != 1:
		done(false)
		return
	await snapshot("legacy-world-listed")
	step("load")
	var at := to_window(list, list.get_item_rect(0).get_center())
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		await process_frame
	if not list.get_selected_items().has(0):
		done(false)
		return
	await click(LOAD)
	if not await wait_until(func() -> bool: return hero() != null, START_TIMEOUT_S):
		done(false)
		return
	await snapshot("legacy-world-loaded")
	done(true)
