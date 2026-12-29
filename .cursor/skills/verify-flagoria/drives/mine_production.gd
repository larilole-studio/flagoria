extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const LevelDrive := preload("res://.cursor/skills/verify-flagoria/bin/production_level_drive.gd")
const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const BUILDINGS := "CanvasLayer1/BuildingsButton"


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var hud: ResourceHud = current_scene.find_child("ResourceHud", true, false)
	var center := root.get_visible_rect().get_center()
	var origin := map.local_to_map(map.to_local(interaction.to_world(center)))
	var target: Variant = _find_site(map, interaction, origin)
	if target == null:
		printerr("mine production: no reachable mine site")
		done(false)
		return

	step("grant wood and place a mine through Buildings")
	await grant_resources("AddWood")
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.MINE)
	var start := root.get_final_transform() * (center + Vector2(-60, -64))
	var offset := (
		to_window(map, map.map_to_local(target)) - to_window(map, map.map_to_local(origin))
	)
	await BuildDrag.drag_touch(self, start, start + offset, func() -> void: pass)
	var mine: Dictionary = map.structure_placement_at(target)
	if (
		mine.get("name") != "mine"
		or mine.get("owner") != get_multiplayer().get_unique_id()
		or not map.mine_production.is_producing(mine["id"])
		or not _shows_stone(inventory, hud, 0)
	):
		printerr("mine production: placed mine or starting stone HUD is missing")
		done(false)
		return

	step("snapshot the placed mine with zero stone")
	await snapshot("before-cycle")
	var producers := current_scene.get_node("World/ProductionUpgrades") as ProductionUpgrades
	var owner := get_multiplayer().get_unique_id()
	step("wait for the first cycle to fill the stockpile")
	var ready := await wait_until(
		func() -> bool: return producers.stockpile_for(owner).y == 4, 40.0
	)
	step("collect the stockpile through the building menu")
	var credited := (
		ready
		and _shows_stone(inventory, hud, 0)
		and await LevelDrive.collect(self, target, "pending-stockpile")
		and _shows_stone(inventory, hud, 4)
	)
	await snapshot("after-cycle")
	if not credited:
		printerr("mine production: expected four stone in the inventory and HUD")
	var upgraded := (
		credited
		and await (
			LevelDrive
			. upgrade(
				self,
				target,
				"mine",
				"Short 11",
				[
					[Vector2i(25, 15), "25 + 15", "16/min +8/min"],
					[Vector2i(45, 25), "45 + 25", "24/min +8/min"],
					[Vector2i(65, 35), "65 + 35", "32/min +8/min"],
				]
			)
		)
	)
	var marker := map.get_node_or_null("MineCart_%d/LevelMarker" % mine["id"]) as Label
	if not upgraded or marker == null or marker.text != "Lv 4":
		done(false)
		return

	var stone_before := inventory.count_of(Inventory.STONE)
	step("observe the Level 4 mine credit 16 stone at 32 stone/min")
	var paid := await wait_until(
		func() -> bool: return producers.stockpile_for(owner).y == 16, 40.0
	)
	paid = (
		paid
		and await LevelDrive.collect(self, target, "mine-level-four-stockpile")
		and _shows_stone(inventory, hud, stone_before + 16)
	)
	if paid:
		await snapshot("mine-level-four-payout")
	else:
		printerr("mine production: expected sixteen more stone in the inventory and HUD")
	done(paid)


func _find_site(map: TileMap, interaction: Interaction, origin: Vector2i) -> Variant:
	var placer := ConstructionPlacer.new(map)
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			var cell := origin + Vector2i(dx, dy)
			if (
				interaction.in_reach(cell)
				and map.has_live_rock(cell + Vector2i.DOWN)
				and placer.can_place_geometry(BuildCosts.MINE, [cell]).is_empty()
			):
				return cell
	return null


func _shows_stone(inventory: Inventory, hud: ResourceHud, count: int) -> bool:
	return (
		inventory.count_of(Inventory.STONE) == count
		and hud.stone_label.is_visible_in_tree()
		and hud.stone_label.text == str(count)
	)
