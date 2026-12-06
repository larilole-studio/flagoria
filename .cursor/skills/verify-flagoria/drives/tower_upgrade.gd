extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const POPUP := "CanvasLayer1/TowerUpgrade"
const UPGRADE_BUTTON := POPUP + "/Rows/Upgrade"
const BUILDINGS := "CanvasLayer1/BuildingsButton"


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	step("place a wooden tower with a wood-only grant")
	await grant_resources("AddWood")
	if interaction.mode != Interaction.Mode.INTERACT:
		await toggle_mode()
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.TOWER)
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	var anchor := _tower_anchor(map, interaction, origin)
	if anchor == origin:
		_fail("no clear tower site in reach")
		return
	var drag_start := root.get_final_transform() * (center + Vector2(-60, -64))
	var offset := (
		to_window(map, map.map_to_local(anchor)) - to_window(map, map.map_to_local(origin))
	)
	await BuildDrag.drag_touch(self, drag_start, drag_start + offset)
	if not await wait_until(
		func() -> bool: return map.structure_placement_at(anchor).get("name") == DefenseStats.WOOD,
		3.0
	):
		_fail("the wooden tower did not place")
		return
	done(await _upgrade(map, anchor))


func _upgrade(map: TileMap, anchor: Vector2i) -> bool:
	step("select the tower flag and check the stone shortage")
	await tap_key(KEY_1)
	await tap_cell(anchor + Vector2i.UP)
	var popup: WorldTooltip = current_scene.get_node(POPUP)
	var button: Button = current_scene.get_node(UPGRADE_BUTTON)
	var shortage: RichTextLabel = popup.get_node("Rows/Shortage")
	if not await wait_until(button.is_visible_in_tree, 3.0):
		printerr("tower upgrade: selecting the flag did not show the upgrade")
		return false
	if (
		not button.disabled
		or not shortage.is_visible_in_tree()
		or " ".join(shortage.get_parsed_text().split(" ", false)).strip_edges() != "Short 8"
		or not Bounds.check(self, popup, 1)
	):
		printerr("tower upgrade: expected a visible disabled action and stone shortage")
		return false
	await snapshot("upgrade-shortage")

	step("fund the upgrade and check the enabled action")
	await grant_resources()
	if not await wait_until(func() -> bool: return popup.visible and not button.disabled, 3.0):
		printerr("tower upgrade: the funded upgrade did not become available")
		return false
	if shortage.is_visible_in_tree() or not Bounds.check(self, popup, 1):
		return false
	var quote: RichTextLabel = popup.get_node("Rows/Price")
	if (
		" ".join(quote.get_parsed_text().split(" ", false)) != "10 + 8"
		or button.accessibility_name != "Upgrade, 10 wood and 8 stone"
	):
		printerr("tower upgrade: incorrect visible or accessible price")
		return false
	await snapshot("upgrade-available")

	step("pay for the upgrade")
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var before := BuildCosts.balance(inventory)
	await click(UPGRADE_BUTTON)
	var upgraded := await wait_until(
		func() -> bool: return map.structure_placement_at(anchor).get("upgrade_level") == 1, 3.0
	)
	await snapshot("tower-upgraded")
	return (
		upgraded
		and not button.is_visible_in_tree()
		and BuildCosts.balance(inventory) == before - Vector2i(10, 8)
	)


func _tower_anchor(map: TileMap, interaction: Interaction, origin: Vector2i) -> Vector2i:
	var placer := ConstructionPlacer.new(map)
	for dx in [3, 4, 5, 2, 1, 0, -1, -2, -3, -4, -5]:
		for dy in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5]:
			var cell := origin + Vector2i(dx, dy)
			if (
				cell != origin
				and interaction.in_reach(cell)
				and placer.can_place_geometry(BuildCosts.TOWER, [cell]).is_empty()
			):
				return cell
	return origin
