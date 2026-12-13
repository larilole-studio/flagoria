extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const Prompt := preload("res://Scripts/shell/android_update_prompt.gd")
const DIM := "AndroidUpdatePrompt/Dim"
const PANEL := DIM + "/Panel"
const TITLE := PANEL + "/Margin/VBox/Title"
const BUTTONS := PANEL + "/Margin/VBox/Buttons/"
const PREVIEW_URL := (
	"https://github.com/larilole-studio/flagoria/releases/download/" + "v99.0.0-test.10/preview.apk"
)

var opened_urls: Array[String] = []


func run() -> void:
	Prompt.preview_open_url = opened_urls.append
	if not await load_preview(Vector2i(960, 540)):
		done(false)
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	await snapshot("update-prompt-landscape")
	step("dismiss with Later")
	await click(BUTTONS + "Later")
	if current_scene.get_node(DIM).visible or not opened_urls.is_empty():
		done(false)
		return

	if not await load_preview(Vector2i(1080, 1920)):
		done(false)
		return
	await snapshot("update-prompt-portrait")
	step("confirm Update")
	await click(BUTTONS + "Update")
	done(not current_scene.get_node(DIM).visible and opened_urls == [PREVIEW_URL])


func load_preview(window_size: Vector2i) -> bool:
	root.size = window_size
	if change_scene_to_file(MAIN) != OK:
		printerr("drive: could not load main scene")
		return false
	await scene_changed
	await process_frame
	await process_frame
	var panel: Control = current_scene.get_node(PANEL)
	var title: Label = current_scene.get_node(TITLE)
	var panel_rect := pixel_rect(panel)
	var viewport_rect := Rect2(Vector2.ZERO, Vector2(window_size))
	if (
		root.size != window_size
		or not panel.is_visible_in_tree()
		or not viewport_rect.encloses(panel_rect)
	):
		printerr(
			(
				"drive: popup does not fit %s (window %s, panel %s)"
				% [window_size, root.size, panel_rect]
			)
		)
		return false
	if title.text != "New version available (v99.0.0-test.10). Update?":
		printerr("drive: unexpected prompt text")
		return false
	for action in ["Later", "Update"]:
		var button: Button = current_scene.get_node(BUTTONS + action)
		var button_rect := pixel_rect(button)
		if not panel_rect.encloses(button_rect) or button_rect.size.y < 48:
			printerr("drive: %s button does not fit or is too small (%s)" % [action, button_rect])
			return false
	return true


func pixel_rect(control: Control) -> Rect2:
	var origin := to_window(control, Vector2.ZERO)
	return Rect2(origin, to_window(control, control.size) - origin)
