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

	step("load a kingdom with 20 sawmills away from the build site")
	var rows: Array = map.structures_for_sync(true)
	var owner := get_multiplayer().get_unique_id()
	var target: Vector2i = sites.good
	for i in range(20):
		rows.append(["sawmill", owner, target + Vector2i(30 + 4 * (i % 5), 4 * floori(i / 5.0))])
	if map.replace_structures(rows) != rows.size():
		done(false)
		return
	await click(BUILDINGS)
	await _choose_building(BuildPlacement.Tool.SAWMILL)
	step("attempt to place a 21st sawmill beside a tree")
	var refused := [false]
	await _drag(
		map,
		interaction,
		target,
		func() -> void:
			refused[0] = (
				interaction.build.reasons == ["kingdom cap reached (20)"]
				and not interaction.build.cell_ok.has(true)
			)
			await snapshot("sawmill-cap-reached")
	)
	done(
		(
			refused[0]
			and map.placed_structures().size() == rows.size()
			and map.structure_placement_at(target).is_empty()
			and hud.stone_label.text == "999"
		)
	)
