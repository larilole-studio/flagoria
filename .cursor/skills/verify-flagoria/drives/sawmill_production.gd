## fixture
## launch: --seed 4
extends "res://.cursor/skills/verify-flagoria/drives/place_sawmill.gd"

const LevelDrive := preload("res://.cursor/skills/verify-flagoria/bin/production_level_drive.gd")


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var hud: ResourceHud = current_scene.find_child("ResourceHud", true, false)
	var target: Variant = _production_site(map, interaction)
	for action in ["ui_down", "ui_right", "ui_up", "ui_left", "ui_left", "ui_down"]:
		if target != null:
			break
		await _walk(action)
		target = _production_site(map, interaction)
	if target == null:
		printerr("sawmill production: no reachable sawmill site")
		done(false)
		return

	step("grant placement stone and place a sawmill through Buildings")
	inventory.add(Inventory.STONE, 8)
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.SAWMILL)
	await _drag(map, interaction, target)
	var sawmill: Dictionary = map.structure_placement_at(target)
	if (
		sawmill.get("name") != "sawmill"
		or sawmill.get("owner") != get_multiplayer().get_unique_id()
		or not map.sawmill_production.is_producing(sawmill["id"])
		or not _shows_resources(inventory, hud, 0)
	):
		printerr("sawmill production: expected a placed sawmill with zero wood and zero stone")
		done(false)
		return

	step("snapshot before the first payout")
	await snapshot("before-cycle")
	var producers := current_scene.get_node("World/ProductionUpgrades") as ProductionUpgrades
	var owner := get_multiplayer().get_unique_id()
	step("wait for the first cycle to fill the stockpile")
	var ready := await wait_until(
		func() -> bool: return producers.stockpile_for(owner).x == 6, 40.0
	)
	step("collect the stockpile through the building menu")
	var credited := (
		ready
		and _shows_resources(inventory, hud, 0)
		and await LevelDrive.collect(self, target, "pending-stockpile")
		and _shows_resources(inventory, hud, 6)
	)
	await snapshot("after-cycle")
	if not credited:
		printerr("sawmill production: expected six wood and zero stone in the inventory and HUD")
	done(
		(
			credited
			and await LevelDrive.upgrade(
				self,
				target,
				"sawmill",
				"Short 14 + 10",
				[[Vector2i(20, 10), "20 + 10", "24/min +12/min"]]
			)
		)
	)


func _production_site(map: TileMap, interaction: Interaction) -> Variant:
	var placer := ConstructionPlacer.new(map)
	for cell in _nearby_cells(map, interaction):
		if placer.can_place_geometry(BuildCosts.SAWMILL, [cell]).is_empty():
			return cell
	return null


func _shows_resources(inventory: Inventory, hud: ResourceHud, wood: int) -> bool:
	return (
		inventory.count_of(Inventory.WOOD) == wood
		and inventory.count_of(Inventory.STONE) == 0
		and hud.label.is_visible_in_tree()
		and hud.stone_label.is_visible_in_tree()
		and hud.label.text == str(wood)
		and hud.stone_label.text == "0"
	)
