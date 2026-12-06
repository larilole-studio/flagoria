extends RefCounted

const DriveBase := preload("res://.cursor/skills/verify-flagoria/bin/drive_base.gd")
const UPGRADE := "CanvasLayer1/ProductionLevel/Rows/Upgrade"


static func upgrade(drive: DriveBase, target: Vector2i, kind: String, upgrades: Array) -> bool:
	drive.step("open the %s upgrade menu" % kind)
	await drive.grant_resources()
	await drive.tap_key(KEY_1)
	await drive.tap_cell(target)
	var map: TileMap = drive.current_scene.get_node(DriveBase.WORLD_MAP)
	var inventory: Inventory = drive.current_scene.get_node(DriveBase.INVENTORY)
	var button: Button = drive.current_scene.get_node(UPGRADE)
	if not await drive.wait_until(button.is_visible_in_tree, 3.0):
		printerr("%s: the upgrade menu did not open" % kind)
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
		await drive.snapshot("%s-level-%s" % [kind, ["two", "three"][i]])
	return true


static func _visible_text(line: RichTextLabel) -> String:
	return " ".join(line.get_parsed_text().split(" ", false))
