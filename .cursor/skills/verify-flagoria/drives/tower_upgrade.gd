## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const POPUP := "CanvasLayer1/TowerUpgrade"
const UPGRADE_BUTTON := POPUP + "/Rows/Upgrade"
const BUILDINGS := "CanvasLayer1/BuildingsButton"

var _raid_direction := Vector2i.ZERO


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	# Spawn only the fixture raider so ambient targets do not share the cooldown.
	mobs.set_physics_process(false)
	for ambient in mobs.mobs():
		if ambient.mob_type != MobCatalog.TRADER:
			ambient.queue_free()
	step("place a wooden tower with a wood-only grant")
	await grant_resources("AddWood")
	if interaction.mode != Interaction.Mode.INTERACT:
		await toggle_mode()
	await click(BUILDINGS)
	var picker: RadialMenu = current_scene.get_node(BuildPlacement.RADIAL_PATH)
	if not picker.visible or not _has_one_defense(picker):
		_fail("the building picker does not show the expected choices")
		return
	await snapshot("single-defense-entry")
	await _choose_building(BuildPlacement.Tool.TOWER)
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	var anchor := _tower_anchor(map, interaction, origin)
	if anchor == origin:
		_fail("no clear tower site with a raid approach in reach")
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
	if not await _upgrade(map, anchor):
		_fail("the tower upgrade did not reach the expected level")
		return
	done(await after_upgrade(map, mobs, anchor))


func after_upgrade(map: TileMap, mobs: MobSpawner, anchor: Vector2i) -> bool:
	return await _repel_raid(map, mobs, anchor)


func _has_one_defense(picker: RadialMenu) -> bool:
	var titles: Array[String] = []
	for index in picker.option_count():
		titles.append(picker.option_entry(index).title)
	return titles.size() == 8 and titles.count("Tower") == 1 and not titles.has("Ballista")


func _upgrade(map: TileMap, anchor: Vector2i) -> bool:
	step("select the tower flag and check the stone shortage")
	await tap_key(KEY_1)
	await tap_cell(anchor + Vector2i.UP)
	var popup: WorldTooltip = current_scene.get_node(POPUP)
	var button: Button = current_scene.get_node(UPGRADE_BUTTON)
	var shortage: RichTextLabel = popup.get_node("Rows/Shortage")
	if (
		not await wait_until(button.is_visible_in_tree, 3.0)
		or not button.disabled
		or not shortage.is_visible_in_tree()
		or " ".join(shortage.get_parsed_text().split(" ", false)).strip_edges() != "Short 8"
		or not await _check_layouts(popup)
	):
		printerr("tower upgrade: expected a visible disabled action and stone shortage")
		return false
	await snapshot("upgrade-shortage")

	step("fund the upgrade and check the enabled action")
	await grant_resources()
	if not await wait_until(func() -> bool: return popup.visible and not button.disabled, 3.0):
		printerr("tower upgrade: the funded upgrade did not become available")
		return false
	if (
		shortage.is_visible_in_tree()
		or not Bounds.check(self, popup, 1)
		or not _check_quote(popup, button, "10 + 8", "Upgrade to level 2, 10 wood and 8 stone")
	):
		return false
	await snapshot("upgrade-available")

	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var before := BuildCosts.balance(inventory)
	var gain: Label = popup.get_node("Rows/Gain")
	var land: LandScore = current_scene.get_node("World/LandScore")
	step("buy Lv 2 and check the Lv 3 quote")
	await click(UPGRADE_BUTTON)
	if (
		map.structure_placement_at(anchor).get("upgrade_level") != 1
		or BuildCosts.balance(inventory) != before - Vector2i(10, 8)
		or not _check_quote(popup, button, "20 + 16", "Upgrade to level 3, 20 wood and 16 stone")
		or not Bounds.check(self, popup, 1)
	):
		return false
	await snapshot("tower-level-2")

	step("upgrade to Ballista and check its longer range")
	await click(UPGRADE_BUTTON)
	if (
		map.structure_placement_at(anchor).get("upgrade_level") != 2
		or BuildCosts.balance(inventory) != before - Vector2i(30, 24)
		or gain.text != "Max level"
		or land.selected_firing_range() != 128.0
		or not Bounds.check(self, popup, 0)
	):
		return false
	await snapshot("ballista-level-3")
	return true


func _check_layouts(popup: WorldTooltip) -> bool:
	var original := root.size
	var fits := true
	for window in [
		Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(960, 540), Vector2i(1080, 1920)
	]:
		root.size = window
		await process_frame
		await process_frame
		if root.size != window or not Bounds.check(self, popup, 1):
			printerr("tower upgrade: popup bounds failed at %s" % window)
			fits = false
			break
		var viewport := popup.get_viewport_rect()
		for corner in [viewport.position, viewport.end]:
			popup.place_at(corner)
			fits = Bounds.check(self, popup, 1) and fits
	root.size = original
	await process_frame
	await process_frame
	return fits


func _check_quote(popup: WorldTooltip, button: Button, price: String, accessible: String) -> bool:
	var quote: RichTextLabel = popup.get_node("Rows/Price")
	if (
		" ".join(quote.get_parsed_text().split(" ", false)) != price
		or button.accessibility_name != accessible
	):
		printerr("tower upgrade: incorrect visible or accessible price")
		return false
	return true


func _repel_raid(map: TileMap, mobs: MobSpawner, anchor: Vector2i) -> bool:
	step("send a raider down the clear approach and watch the Lv 3 shot")
	var guns: TowerGuns = current_scene.get_node("World/TowerGuns")
	# Use the same live raid setup as the wave defense drive.
	root.get_node("GameSettings").set_raids_enabled(true, false)
	var flag := anchor + Vector2i.UP
	var centre := map.to_global(map.map_to_local(flag))
	var start := map.to_global(map.map_to_local(flag + _raid_direction * 7))
	var raider := (
		mobs.spawner.spawn(
			{
				"name": "upgrade_raider",
				"type": MobCatalog.SLIME,
				"pos": mobs.to_local(start),
				"seed": 11
			}
		)
		as Mob
	)
	if raider == null:
		return false
	raider.hp = 3
	raider.assign_raid(flag, map.structure_placement_at(anchor)["id"])
	if not await wait_until(_long_shot.bind(guns, raider, centre), 3.0):
		printerr("tower upgrade: Lv 3 did not shoot the raider beyond the Lv 2 range")
		return false
	await snapshot("long-range-raid-shot")
	var defeated := await wait_until(func() -> bool: return not is_instance_valid(raider), 4.0)
	if not defeated:
		printerr("tower upgrade: the Lv 3 shot did not clear the raid")
		return false
	await snapshot("raid-repelled")
	return true


func _long_shot(guns: TowerGuns, raider: Mob, centre: Vector2) -> bool:
	if not is_instance_valid(raider):
		return false
	for arrow in guns.arrows:
		if (
			arrow.target == raider
			and arrow.from.is_equal_approx(centre)
			and arrow.from.distance_to(arrow.to) > 96.0
			and arrow.damage == 3
			and arrow.elapsed >= 0.18
		):
			return true
	return false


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
				_raid_direction = _open_approach(map, cell + Vector2i.UP)
				if _raid_direction != Vector2i.ZERO:
					return cell
	return origin


func _open_approach(map: TileMap, flag: Vector2i) -> Vector2i:
	var player := hero().global_position
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var spawn: Vector2i = flag + direction * 7
		if player.distance_to(map.to_global(map.map_to_local(spawn))) < Mob.CHASE_RADIUS + 16.0:
			continue
		var clear := true
		for distance in range(2, 8):
			if not map.is_clear_ground(flag + direction * distance):
				clear = false
				break
		if clear:
			return direction
	return Vector2i.ZERO
