extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const MENU_ROWS := MENU_PANEL + "/Panel/Margin/VBox"
const TUNING_BUTTON := ADMIN_PAGE + "/Tuning"
const CONTENT := "CanvasLayer1/InGameMenu/TuningPanel/Margin/Content"
const CATEGORIES := CONTENT + "/Body/CategoryScroll"
const TABS := CATEGORIES + "/Categories/"
const ECONOMY := TABS + "EconomyCategories/"
const COMBAT := TABS + "UnitsandcombatCategories/"
const WORLD := TABS + "WorldandvisualsCategories/"
const SCROLL := CONTENT + "/Body/Scroll"
const ROWS := SCROLL + "/Rows"
const HEADER := CONTENT + "/Header"
const CONFIRM_RESET := CONTENT + "/ConfirmReset"
const CASTLE_WOOD := ROWS + "/building_castle_wood"
const PLANK_WOOD := ROWS + "/building_plank_wood"
const MINE_WOOD := ROWS + "/building_mine_wood"
const REFUND_SHARE := ROWS + "/building_refund_share"
const RESET := "/ResetSlot/Reset"
const WINDOW_SIZE := Vector2i(2400, 1080)
const SCREEN_MARGIN := 12.0
const MARGIN_TOLERANCE := 1.0
const ROW_COUNTS := {
	ECONOMY + "Buildingcosts": 13,
	ECONOMY + "Mine": 2,
	ECONOMY + "Sawmill": 2,
	ECONOMY + "Handmining": 2,
	ECONOMY + "Chopping": 6,
	ECONOMY + "Trader": 3,
	COMBAT + "Soldiers": 6,
	COMBAT + "Movement": 2,
	COMBAT + "Bomb": 5,
	COMBAT + "Command": 3,
	COMBAT + "Buildings": 9,
	WORLD + "Visuals": 3,
}


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = WINDOW_SIZE
	if not await start_game():
		return

	if (
		not await _edit_building_costs()
		or not await _check_costs_layouts()
		or not await _visit_categories()
	):
		return

	step("return to Menu and preview a castle")
	await _touch(HEADER + "/Close")
	if not current_scene.get_node(TUNING_BUTTON).is_visible_in_tree():
		_fail("Close did not return to Admin")
		return
	await _touch(ADMIN_PAGE + "/Back")
	await _touch(MENU_ROWS + "/Resume")
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.CASTLE)
	if not await _show_preview(BuildCosts.CASTLE, Vector2i(36, 15), "castle-build-preview"):
		_fail("no reachable castle preview showing 36 wood and 15 stone")
		return
	if not await _reload_with_mine_price() or not await _reset_prices():
		return
	done(true)


func _reload_with_mine_price() -> bool:
	step("set Mine wood to 20, save, and load from Worlds")
	await _touch(MENU_BUTTON)
	await _touch(ADMIN_BUTTON)
	await _touch(TUNING_BUTTON)
	await _choose_category("Economy", ECONOMY + "Buildingcosts")
	for i in 5:
		await _touch(MINE_WOOD + "/Increase")
	if not _shows_value(MINE_WOOD, "20"):
		return _fail("Mine wood did not reach 20")
	await _touch(HEADER + "/Close")
	await _touch(ADMIN_PAGE + "/Back")
	await _touch(SAVE_BUTTON)
	await _touch(MENU_ROWS + "/MainMenu")
	if not await wait_until(menu_root_visible, 10.0):
		return _fail("Main menu did not reopen")
	await click(WORLDS_BUTTON)
	var list: ItemList = current_scene.get_node(WORLDS_VIEW + "/Body/ListInset/Scroll/List")
	if list.item_count != 1:
		return _fail("expected one saved world")
	await _touch_at(to_window(list, list.get_item_rect(0).get_center()))
	await click(WORLDS_VIEW + "/Body/Actions/Load")
	if not await wait_until(func() -> bool: return hero() != null, 10.0):
		return _fail("saved world did not load")
	await grant_resources()
	await click("CanvasLayer1/BuildingsButton")
	await _choose_building(BuildPlacement.Tool.MINE)
	return (
		await _show_preview(BuildCosts.MINE, Vector2i(20, 0), "mine-build-preview-20")
		or _fail("no reachable mine preview showing 20 wood after loading")
	)


func _reset_prices() -> bool:
	step("reset the Mine wood row")
	await _touch(MENU_BUTTON)
	await _touch(ADMIN_BUTTON)
	await _touch(TUNING_BUTTON)
	await _choose_category("Economy", ECONOMY + "Buildingcosts")
	var reset: Button = current_scene.get_node(MINE_WOOD + RESET)
	if not (
		_shows_value(MINE_WOOD, "20")
		and reset.is_visible_in_tree()
		and reset.text == "Reset"
		and reset.tooltip_text == "Reset to 15"
		and current_scene.get_node(MINE_WOOD + "/Value").has_theme_color_override("font_color")
		and _check_touch_targets(MINE_WOOD + "/ResetSlot")
	):
		return _fail("Mine wood reset did not show its default or meet the touch target")
	if not await _check_clipboard(MINE_WOOD, "building.mine_wood (default 15, current 20)"):
		return false
	await snapshot("mine-wood-reset")
	await _touch(MINE_WOOD + RESET)
	if (
		not _shows_value(MINE_WOOD, "15")
		or reset.is_visible_in_tree()
		or current_scene.get_node(MINE_WOOD + "/Value").has_theme_color_override("font_color")
	):
		return _fail("row reset did not restore Mine wood and hide its reset control")
	if not await _check_clipboard(MINE_WOOD, "building.mine_wood (default 15, current 15)"):
		return false
	await _touch(MINE_WOOD + "/Increase")
	await _choose_category("Economy", ECONOMY + "Mine")
	await _touch(ROWS + "/mine_cycle_seconds/Increase")
	if not _shows_value(ROWS + "/mine_cycle_seconds", "60.5"):
		return _fail("Mine cycle did not change before Reset all")
	await _choose_category("Economy", ECONOMY + "Buildingcosts")
	return await _confirm_reset_all()


func _check_clipboard(row: String, expected: String) -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	step("check Copy writes %s" % expected)
	await click(row + "/Copy")
	var copied := DisplayServer.clipboard_get()
	return copied == expected or _fail("expected clipboard '%s', got '%s'" % [expected, copied])


func _confirm_reset_all() -> bool:
	step("cancel Reset all, then open it again and confirm")
	if not _check_touch_targets(HEADER):
		return _fail("undersized Tuning header button")
	await _touch(HEADER + "/ResetAll")
	if not _check_touch_targets(CONFIRM_RESET):
		return _fail("undersized reset confirmation button")
	await snapshot("reset-all-confirm")
	await _touch(CONFIRM_RESET + "/CancelReset")
	if not _shows_value(MINE_WOOD, "16"):
		return _fail("cancel changed Mine wood")
	await _touch(HEADER + "/ResetAll")
	await _touch(CONFIRM_RESET + "/ApplyReset")
	if not (
		_shows_value(MINE_WOOD, "15")
		and _shows_value(CASTLE_WOOD, "35")
		and _shows_value(PLANK_WOOD, "1")
		and not current_scene.get_node(MINE_WOOD + RESET).is_visible_in_tree()
	):
		return _fail("Reset all did not restore the building costs")
	await snapshot("reset-all-result")
	await _choose_category("Economy", ECONOMY + "Mine")
	return (
		_shows_value(ROWS + "/mine_cycle_seconds", "60")
		or _fail("Reset all did not restore the Mine tab")
	)


func _edit_building_costs() -> bool:
	step("open Tuning on Building costs")
	await _touch(MENU_BUTTON)
	await _touch(ADMIN_BUTTON)
	if not current_scene.get_node(TUNING_BUTTON).is_visible_in_tree():
		return _fail("Menu touch did not show Tuning")
	await _touch(TUNING_BUTTON)
	if not _shows_value(CASTLE_WOOD, "35") or not _check_touch_targets(TABS):
		_fail("Building costs or its category tabs are missing")
		return false
	await snapshot("building-costs")

	step("increase Castle wood from 35 to 36")
	var increase: Button = current_scene.get_node(CASTLE_WOOD + "/Increase")
	var before_position := increase.get_global_rect().position
	await _touch(CASTLE_WOOD + "/Increase")
	if (
		not _shows_value(CASTLE_WOOD, "36")
		or not before_position.is_equal_approx(increase.get_global_rect().position)
	):
		_fail("Castle wood did not update to 36 with a stable stepper position")
		return false
	await snapshot("castle-wood-36")

	step("decrease Plank wood to its minimum and tap again")
	await _touch(PLANK_WOOD + "/Decrease")
	var reached_floor := _shows_value(PLANK_WOOD, "0")
	await _touch(PLANK_WOOD + "/Decrease")
	return (
		(reached_floor and _shows_value(PLANK_WOOD, "0"))
		or _fail("Plank wood did not stop at zero")
	)


func _check_costs_layouts() -> bool:
	if DisplayServer.get_name() == "headless":
		return await _check_costs_layout("headless")
	for spec in [
		["desktop", Vector2i(1920, 1080)],
		["compact-landscape", Vector2i(960, 540)],
		["landscape", WINDOW_SIZE],
	]:
		root.size = spec[1]
		await process_frame
		await process_frame
		if root.size != spec[1]:
			return _fail("could not resize Tuning to %s" % spec[1])
		await _touch(ECONOMY + "Buildingcosts")
		if not await _check_costs_layout(spec[0]):
			return false
	return true


func _check_costs_layout(label: String) -> bool:
	step("check Tuning margins and scroll Building costs at %s" % label)
	var content: Control = current_scene.get_node(CONTENT)
	var bounds := content.get_global_rect()
	var viewport := root.get_visible_rect()
	var leading := bounds.position - viewport.position
	var trailing := viewport.end - bounds.end
	for gap in [leading.x, leading.y, trailing.x, trailing.y]:
		if absf(gap - SCREEN_MARGIN) > MARGIN_TOLERANCE:
			return _fail("Tuning margins at %s: %s, %s logical px" % [label, leading, trailing])
	for path in [HEADER, CATEGORIES, SCROLL]:
		var region: Control = current_scene.get_node(path)
		if not region.is_visible_in_tree() or not bounds.encloses(region.get_global_rect()):
			return _fail("%s escapes the Tuning content at %s" % [region.name, label])
	var scroll: ScrollContainer = current_scene.get_node(SCROLL)
	var row: Control = current_scene.get_node(CASTLE_WOOD)
	var clip := scroll.get_global_rect()
	var row_bounds := row.get_global_rect()
	if not clip.encloses(row_bounds):
		return _fail(
			"Castle wood row %s escapes the %s row viewport %s" % [row_bounds, label, clip]
		)
	if (
		not _check_touch_targets(CASTLE_WOOD)
		or not _check_touch_targets(CASTLE_WOOD + "/ResetSlot")
	):
		return _fail("undersized Castle wood row control at %s" % label)
	return await _scroll_costs(label)


func _scroll_costs(label: String) -> bool:
	var scroll: ScrollContainer = current_scene.get_node(SCROLL)
	var last: Control = current_scene.get_node(REFUND_SHARE)
	var clip := scroll.get_global_rect()
	if scroll.scroll_vertical != 0 or last.get_global_rect().end.y <= clip.end.y:
		return _fail("expected the final Building costs row below the clip at %s" % label)
	var plus: Button = current_scene.get_node(CASTLE_WOOD + "/Increase")
	var start := to_window(plus, plus.size / 2.0)
	var height := to_window(scroll, scroll.size).y - to_window(scroll, Vector2.ZERO).y
	await BuildDrag.drag_touch(self, start, start - Vector2(0, height * 0.4))
	if scroll.scroll_vertical <= 0 or not _shows_value(CASTLE_WOOD, "36"):
		return _fail("a drag from the stepper should scroll without changing Castle wood")
	var lower := to_window(scroll, scroll.size * Vector2(0.3, 0.8))
	var upper := to_window(scroll, scroll.size * Vector2(0.3, 0.2))
	for _drag in 8:
		if clip.encloses(last.get_global_rect()):
			break
		await BuildDrag.drag_touch(self, lower, upper)
	if not last.is_visible_in_tree() or not clip.encloses(last.get_global_rect()):
		return _fail("the final Building costs row is clipped at %s" % label)
	await snapshot("building-costs-%s-last-row" % label)
	return true


func _choose_category(section: String, tab: String) -> void:
	var header: Button = current_scene.get_node(TABS + section)
	if not header.button_pressed:
		await _touch(TABS + section)
	await _touch(tab)


func _visit_categories() -> bool:
	step("collapse Economy and visit every grouped category")
	await _touch(TABS + "Economy")
	if current_scene.get_node(ECONOMY.trim_suffix("/")).visible:
		return _fail("Economy did not collapse")
	for section in ["Economy", "Unitsandcombat", "Worldandvisuals"]:
		await _touch(TABS + section)
		if not _check_touch_targets(TABS + section + "Categories"):
			return _fail("undersized category touch target in " + section)
		var previous_groups := ["Economy", "Unitsandcombat", "Worldandvisuals"]
		previous_groups.erase(section)
		for other in previous_groups:
			if current_scene.get_node(TABS + other + "Categories").visible:
				return _fail("another group stayed open")
		for tab: String in ROW_COUNTS:
			if not tab.begins_with(TABS + section + "Categories/"):
				continue
			await _touch(tab)
			var rows := current_scene.get_node(ROWS)
			if rows.get_child_count() != ROW_COUNTS[tab]:
				return _fail("unexpected row count for " + tab)
			for row in rows.get_children():
				if not _check_touch_targets(str(current_scene.get_path_to(row))):
					return _fail("undersized stepper in " + tab)
	await snapshot("world-and-visuals")
	return true


func _touch(path: String) -> void:
	var control: Control = current_scene.get_node(path)
	await _touch_at(to_window(control, control.size / 2.0))


func _touch_at(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func _shows_value(row: String, expected: String) -> bool:
	var value := current_scene.get_node_or_null(row + "/Value") as Label
	return value != null and value.is_visible_in_tree() and value.text == expected


func _check_touch_targets(parent: String) -> bool:
	for child in current_scene.get_node(parent).get_children():
		if not child is Button:
			continue
		var size := to_window(child, child.size) - to_window(child, Vector2.ZERO)
		if child.size.y < 20 or (root.size == WINDOW_SIZE and minf(size.x, size.y) < 48):
			printerr("tuning: ", child.name, " is only ", size, " screen px")
			return false
	return true


func _show_preview(
	kind: StringName,
	price: Vector2i,
	screen: String,
	walk := ["", "ui_up", "ui_right", "ui_up", "ui_right", "ui_down"]
) -> bool:
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var placer := ConstructionPlacer.new(map)
	for action in walk:
		if not action.is_empty():
			await hold(action, 30)
		var center := root.get_visible_rect().get_center()
		var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
		for dx in [4, 5, 3, -4, -5, -3, 0, 2, -2]:
			for dy in [0, -3, 3, -4, 4, -5, 5, -2, 2]:
				var cell := origin + Vector2i(dx, dy)
				if (
					interaction.in_reach(cell)
					and placer.can_place_geometry(kind, [cell]).is_empty()
				):
					var finger := root.get_final_transform() * (center + Vector2(-60, -64))
					var delta := (
						to_window(map, map.map_to_local(cell))
						- to_window(map, map.map_to_local(origin))
					)
					var shown := [false]
					await BuildDrag.drag_touch(
						self,
						finger,
						finger + delta,
						func() -> void:
							shown[0] = interaction.build.price == price
							if shown[0]:
								await snapshot(screen)
					)
					if shown[0]:
						return true
	return false
