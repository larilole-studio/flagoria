extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const MAIN_GUIDE := "CanvasLayer2/MainMenu/PlayerGuide"
const PAUSE_GUIDE := "CanvasLayer1/InGameMenu/PlayerGuide"
const PAUSE_ROOT := MENU_PANEL + "/Panel/Margin/VBox/"
const CASTLE_ROWS := "CanvasLayer1/ProductionLevel/Rows"
const CASTLE_HELP := CASTLE_ROWS + "/Heading/GuideHelp"
const TIP := "CanvasLayer1/SiegeTips"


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
	if resume.is_visible_in_tree():
		await click(PAUSE_ROOT + "Resume")
		await check_castle_help_and_tip()
	else:
		_fail("closing the guide did not restore Pause")


func check_castle_help_and_tip() -> void:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var castles: Array = map.structures_for_sync(true).filter(
		func(row: Array) -> bool: return row[0] == "castle" and row[1] == 1 and row[5]
	)
	if castles.is_empty():
		_fail("the new world has no home castle")
		return
	var anchor: Vector2i = castles[0][2]
	step("open the home castle panel and tap its help button")
	await tap_key(KEY_3)
	await tap_cell(anchor)
	var help := current_scene.get_node(CASTLE_HELP) as Button
	if not await wait_until(help.is_visible_in_tree, 3.0):
		_fail("the castle panel did not show its help button")
		return
	await snapshot("castle-guide-help")
	await click(CASTLE_HELP)
	if not await close_siege_guide():
		return

	step("open a siege window at home and follow the first-time tip")
	if not help.is_visible_in_tree():
		await tap_cell(anchor)
	await click(CASTLE_ROWS + "/DeclareSiege")
	var tip := current_scene.get_node(TIP) as Control
	if not await wait_until(tip.is_visible_in_tree, 3.0):
		_fail("the first siege did not show a tip")
		return
	await snapshot("siege-guide-tip")
	await click(TIP + "/Rows/Actions/TipGuide")
	if await close_siege_guide():
		done(not tip.is_visible_in_tree())


func close_siege_guide() -> bool:
	var guide := current_scene.get_node_or_null(PAUSE_GUIDE)
	var title := guide.find_child("GuideArticleTitle", true, false) as Label if guide else null
	if title == null or not title.is_visible_in_tree() or title.text != "Sieges":
		_fail("the contextual link did not open Sieges")
		return false
	await click(str(current_scene.get_path_to(guide.find_child("GuideClose", true, false))))
	var menu := current_scene.get_node("CanvasLayer1/InGameMenu")
	if menu.is_open():
		_fail("closing a contextual guide did not return to gameplay")
		return false
	return true
