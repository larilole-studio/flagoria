extends RefCounted

const DriveBase := preload("res://.cursor/skills/verify-flagoria/bin/drive_base.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const POPUP := "CanvasLayer1/ProductionLevel"
const UPGRADE := POPUP + "/Rows/Upgrade"
const COLLECT := POPUP + "/Rows/CollectProduction"


static func collect(drive: DriveBase, target: Vector2i, label: String) -> bool:
	await drive.tap_key(KEY_1)
	await drive.tap_cell(target)
	var button: Button = drive.current_scene.get_node(COLLECT)
	if not await drive.wait_until(
		func() -> bool: return button.is_visible_in_tree() and not button.disabled, 3.0
	):
		printerr("stockpile: collect action unavailable")
		return false
	var popup: WorldTooltip = drive.current_scene.get_node(POPUP)
	if not Bounds.check(drive, popup, 2):
		return false
	await drive.snapshot(label)
	await drive.click(COLLECT)
	return await drive.wait_until(func() -> bool: return button.disabled, 5.0)


static func upgrade(
	drive: DriveBase, target: Vector2i, kind: String, expected_shortage: String, upgrades: Array
) -> bool:
	drive.step("open the %s upgrade menu" % kind)
	await drive.tap_key(KEY_1)
	await drive.tap_cell(target)
	var map: TileMap = drive.current_scene.get_node(DriveBase.WORLD_MAP)
	var inventory: Inventory = drive.current_scene.get_node(DriveBase.INVENTORY)
	var button: Button = drive.current_scene.get_node(UPGRADE)
	if not await drive.wait_until(button.is_visible_in_tree, 3.0):
		printerr("%s: the upgrade menu did not open" % kind)
		return false
	var popup: WorldTooltip = drive.current_scene.get_node(POPUP)
	var shortage: RichTextLabel = button.get_parent().get_node("Shortage")
	var level_label: Label = button.get_parent().get_node("Heading/Level")
	if not button.disabled or not shortage.is_visible_in_tree():
		printerr("%s: the shortage must leave a visible disabled action" % kind)
		return false
	if _visible_text(shortage) != expected_shortage:
		printerr("%s: unexpected shortage %s" % [kind, _visible_text(shortage)])
		return false
	if not Bounds.check(drive, popup, 2) or not _check_edges(drive, popup):
		return false
	await drive.process_frame
	await drive.snapshot("%s-shortage" % kind)
	if kind == "mine" and drive.root.size == Vector2i(960, 540):
		if not await _check_mine_near_top(drive, map, target, popup):
			return false
	await drive.grant_resources()
	if not await drive.wait_until(func() -> bool: return button.is_visible_in_tree(), 3.0):
		await drive.tap_cell(target)
	if not await drive.wait_until(func() -> bool: return not button.disabled, 3.0):
		printerr("%s: adding resources did not enable the upgrade" % kind)
		return false
	if shortage.is_visible_in_tree() or not Bounds.check(drive, popup, 2):
		return false
	var rate: RichTextLabel = button.get_parent().get_node("Rate")
	var quote: RichTextLabel = button.get_parent().get_node("Quote")
	await drive.snapshot("%s-level-one" % kind)
	for i in upgrades.size():
		var expected: Array = upgrades[i]
		var price: Vector2i = expected[0]
		var level := i + 2
		drive.step("buy %s level %d" % [kind, level])
		if not await drive.wait_until(
			func() -> bool: return _visible_text(quote) == expected[1], 3.0
		):
			printerr(
				(
					"%s: incorrect price or gain for level %d: %s"
					% [kind, level, quote.get_parsed_text().c_escape()]
				)
			)
			return false
		if not Bounds.check(drive, popup, 2):
			return false
		var balance := BuildCosts.balance(inventory)
		await drive.click(UPGRADE)
		if (
			map.structure_placement_at(target).get("upgrade_level") != i + 1
			or BuildCosts.balance(inventory) != balance - price
		):
			printerr("%s: incorrect level or charge after upgrading to level %d" % [kind, level])
			return false
		if not await drive.wait_until(
			func() -> bool: return _visible_text(rate) == expected[2], 3.0
		):
			printerr(
				(
					"%s: incorrect output rate at level %d: %s"
					% [kind, level, rate.get_parsed_text().c_escape()]
				)
			)
			return false
		if level_label.text != "Lv %d" % level:
			printerr("%s: incorrect level in the tooltip after purchasing level %d" % [kind, level])
			return false
		if not Bounds.check(drive, popup, 2 if button.is_visible_in_tree() else 1):
			return false
		await drive.snapshot("%s-level-%s" % [kind, ["two", "three", "four"][i]])
	return true


static func _check_mine_near_top(
	drive: DriveBase, map: TileMap, target: Vector2i, popup: WorldTooltip
) -> bool:
	drive.step("zoom and walk until the shortage tooltip flips below the mine")
	var zoom := InputEventMagnifyGesture.new()
	zoom.position = Vector2(drive.root.size) * 0.5
	zoom.factor = 2.0
	Input.parse_input_event(zoom)
	var move := InputEventAction.new()
	move.action = &"ui_down"
	move.pressed = true
	Input.parse_input_event(move)
	var flipped := await drive.wait_until(
		func() -> bool:
			var anchor := map.get_global_transform_with_canvas() * map.map_to_local(target)
			return popup.is_visible_in_tree() and popup.get_global_rect().position.y > anchor.y,
		3.0
	)
	var stop := InputEventAction.new()
	stop.action = move.action
	Input.parse_input_event(stop)
	var ok := flipped and Bounds.check(drive, popup, 2)
	if ok:
		await drive.snapshot("mine-shortage-near-top")
	else:
		printerr("mine: shortage tooltip did not fit below the target near the top edge")
	var reset := InputEventMagnifyGesture.new()
	reset.position = zoom.position
	reset.factor = 0.5
	Input.parse_input_event(reset)
	return ok


static func _check_edges(drive: DriveBase, popup: WorldTooltip) -> bool:
	var rect := popup.get_viewport_rect()
	for corner in [
		rect.position,
		rect.end,
		Vector2(rect.end.x, rect.position.y),
		Vector2(rect.position.x, rect.end.y)
	]:
		popup.place_at(corner)
		if not Bounds.check(drive, popup, 2):
			return false
		var bubble := popup.get_global_rect()
		if (
			(corner.y < rect.get_center().y and bubble.position.y <= corner.y)
			or (corner.y > rect.get_center().y and bubble.end.y >= corner.y)
		):
			printerr("world tooltip: card did not move away from %s" % corner)
			return false
	return true


static func _visible_text(line: RichTextLabel) -> String:
	return " ".join(line.get_parsed_text().split(" ", false)).strip_edges()
