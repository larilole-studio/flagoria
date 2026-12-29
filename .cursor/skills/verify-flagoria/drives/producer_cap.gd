## fixture
extends "res://.cursor/skills/verify-flagoria/drives/place_sawmill.gd"
## launch: --seed 4


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var hud: ResourceHud = current_scene.find_child("ResourceHud", true, false)
	await grant_resources()
	var sites := _sites(map, interaction)
	for action in ["ui_down", "ui_right", "ui_up", "ui_left", "ui_left", "ui_down"]:
		if not sites.is_empty():
			break
		await _walk(action)
		sites = _sites(map, interaction)
	if sites.is_empty():
		printerr("producer cap: no reachable sawmill site")
		done(false)
		return

	var rows: Array = map.structures_for_sync(true)
	var owner := get_multiplayer().get_unique_id()
	var target: Vector2i = sites.good
	rows.append(["sawmill", owner, target + Vector2i(30, 0)])
	step("load a kingdom using its starter slot")
	if (
		map.replace_structures(rows) != rows.size()
		or not await _refused(
			map,
			interaction,
			target,
			"Sawmill slots 1/1. Hold a ruin or city to earn more.",
			"sawmill-starter-slot"
		)
	):
		done(false)
		return

	step("load a legacy kingdom with 20 sawmills")
	for i in range(1, 20):
		rows.append(["sawmill", owner, target + Vector2i(30 + 4 * (i % 5), 4 * floori(i / 5.0))])
	done(
		(
			map.replace_structures(rows) == rows.size()
			and await _refused(
				map, interaction, target, "kingdom cap reached (20)", "sawmill-cap-reached"
			)
			and map.placed_structures().size() == rows.size()
			and map.structure_placement_at(target).is_empty()
			and hud.stone_label.text == "999"
		)
	)


func _refused(
	map: TileMap, interaction: Interaction, target: Vector2i, reason: String, capture_name: String
) -> bool:
	await tap_key(KEY_1)
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.SAWMILL)
	var result := [false]
	await _drag(
		map,
		interaction,
		target,
		func() -> void:
			result[0] = (
				reason in interaction.build.reasons and not interaction.build.cell_ok.has(true)
			)
			if capture_name == "sawmill-starter-slot":
				await snapshot("sawmill-starter-slot")
			else:
				await snapshot("sawmill-cap-reached")
	)
	return result[0]
