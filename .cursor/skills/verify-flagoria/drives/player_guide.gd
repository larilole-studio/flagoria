extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42

const MAIN_GUIDE := "CanvasLayer2/MainMenu/PlayerGuide"
const PAUSE_GUIDE := "CanvasLayer1/InGameMenu/PlayerGuide"
const PAUSE_ROOT := MENU_PANEL + "/Panel/Margin/VBox/"


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(960, 540)
		DisplayServer.window_set_size(root.size)
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, 5.0):
		_fail("could not open the main menu")
		return

	step("open the Player Guide from the main menu")
	await click(MENU_ROOT + "/PlayerGuideButton")
	var guide := current_scene.get_node_or_null(MAIN_GUIDE) as Control
	if guide == null or not guide.is_visible_in_tree():
		_fail("Player Guide did not open from the main menu")
		return
	await snapshot("guide-index")

	step("open Sieges from Combat & castles")
	var article_link := guide.find_child("GuidePage_sieges", true, false) as Button
	await click(str(current_scene.get_path_to(article_link)))
	var article := guide.find_child("GuideArticleBody", true, false) as Label
	if not article.is_visible_in_tree():
		_fail("Sieges article did not open")
		return
	await snapshot("guide-sieges")

	step("go back to the index and close the guide")
	await tap_key(KEY_ESCAPE)
	await click(str(current_scene.get_path_to(guide.find_child("GuideClose", true, false))))
	if not menu_root_visible():
		_fail("closing the guide did not restore the main menu")
		return

	step("start a world and reopen the same guide from Pause")
	await host_from_menu()
	if not await wait_until(func() -> bool: return hero() != null, START_TIMEOUT_S):
		_fail("could not start a world from the restored main menu")
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	await click(MENU_BUTTON)
	await click(PAUSE_ROOT + "PlayerGuide")
	guide = current_scene.get_node_or_null(PAUSE_GUIDE) as Control
	if guide == null or not guide.is_visible_in_tree():
		_fail("Player Guide did not open from Pause")
		return
	await snapshot("guide-from-pause")
	await click(str(current_scene.get_path_to(guide.find_child("GuideClose", true, false))))
	var resume := current_scene.get_node(PAUSE_ROOT + "Resume") as Control
	done(resume.is_visible_in_tree())
