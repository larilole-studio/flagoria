extends "res://tests/helpers/test_helpers.gd"
## Interact-mode Tower picker, preview and place (#273).

const CharacterWallDraw := preload("res://Scripts/world/character_wall_draw.gd")


func _clear_tower_site(world, turns := 0) -> Dictionary:
	var s := Structure.rotated(StructurePlacer.load_named("tower_wood"), turns)
	if s == null:
		return {}
	for seed_value in [11, 42, 99, 7, 1, 3, 5]:
		var params := _spawn_params(seed_value, 0.0)
		world.apply_map_params(params)
		world.generate_chunk(Vector2(0, 0))
		for cell: Vector2i in world.get_used_cells(0):
			var cells: Array = StructurePlacer.footprint(s, cell).keys()
			if cells.all(
				func(c): return world.get_cell_source_id(0, c) != -1 and world.predicted_clear(c)
			):
				return {"anchor": cell, "params": params}
	return {}


func _boot_tower_scene(turns := 0) -> Dictionary:
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var menu: Node = scene.get_node("CanvasLayer2/MainMenu")
	menu.hide()
	menu.set_process_unhandled_input(false)
	scene.get_node("CanvasLayer1").show()
	var world = scene.get_node("World/worldMap")
	var site := _clear_tower_site(world, turns)
	var anchor: Variant = site.get("anchor")
	await process_frame
	var interaction: Interaction = scene.get_node("World/Interaction")
	var inventory: Inventory = scene.get_node("Inventory")
	var player = load("res://Scripts/player/character_body_2d.tscn").instantiate()
	player.name = str(scene.multiplayer.get_unique_id())
	var place_cell: Vector2i = anchor if anchor != null else Vector2i(10, 10)
	# Stand just outside the footprint so the player does not occupy it.
	player.position = world.to_global(world.map_to_local(place_cell + Vector2i(0, 3)))
	scene.get_node("World").add_child(player)
	interaction.bind(player)
	await process_frame
	return {
		"scene": scene,
		"world": world,
		"interaction": interaction,
		"inventory": inventory,
		"player": player,
		"anchor": anchor,
		"params": site.get("params"),
	}


func _cell_vp(interaction: Interaction, world, cell: Vector2i) -> Vector2:
	return interaction.get_canvas_transform() * world.to_global(world.map_to_local(cell))


func _test_rotated_tower_front_edge() -> int:
	var ctx := await _boot_tower_scene(1)
	var world: TileMap = ctx["world"]
	var anchor: Variant = ctx["anchor"]
	var tower := StructurePlacer.load_named(DefenseStats.WOOD)
	if not anchor is Vector2i or world.place_structure(tower, anchor, 1, 1) <= 0:
		ctx["scene"].queue_free()
		printerr("FAIL rotated_tower_front_edge: could not place the tower")
		return 1

	var actor := Node2D.new()
	world.add_child(actor)
	var origin := world.map_to_local(anchor)
	var failures := 0
	# A quarter turn moves the anchor to the west edge. The tower art stays upright.
	for sample in [[Vector2(16, 20), 0], [Vector2(16, 24), 2], [Vector2(16, 48), 0]]:
		actor.position = origin + Vector2(sample[0])
		CharacterWallDraw.apply(actor, world, Rect2(-8, -16, 16, 16))
		if actor.z_index != sample[1]:
			printerr(
				(
					"FAIL rotated_tower_front_edge: at %s got layer %d, expected %d"
					% [sample[0], actor.z_index, sample[1]]
				)
			)
			failures += 1
	ctx["scene"].queue_free()
	await process_frame
	return failures


func _test_tower_range_preview() -> int:
	print("-- test_tower_range_preview")
	var ctx := await _boot_tower_scene()
	var site: Variant = ctx["anchor"]
	if not site is Vector2i:
		printerr("FAIL tower_range_preview: no tower site")
		ctx["scene"].queue_free()
		await process_frame
		return 1
	var interaction: Interaction = ctx["interaction"]
	var land: LandScore = ctx["scene"].get_node("World/LandScore")
	var settings := root.get_node("GameSettings")
	var before: float = settings.tower_range
	settings.set_tower_range(112.0, false)
	interaction.set_mode(Interaction.Mode.INTERACT)
	interaction.build.set_tool(BuildPlacement.Tool.TOWER)
	var vp := _cell_vp(interaction, ctx["world"], site)
	interaction.build.update_preview(vp, vp)
	var correct := BuildPreview.firing_range(interaction) == 112.0
	interaction.build.set_tool(BuildPlacement.Tool.CUT)
	correct = correct and BuildPreview.firing_range(interaction) == 0.0
	var anchor: Vector2i = site
	var flag := anchor + Vector2i.UP
	var tower := StructurePlacer.load_named("tower_wood")
	var id: int = ctx["world"].place_structure(tower, anchor, 1)
	correct = correct and id > 0 and land.select_cell(flag) == id
	correct = correct and land.selected_firing_range() == 112.0
	land.select_cell(anchor + Vector2i(6, 0))
	correct = correct and land.selected_firing_range() == 0.0
	settings.set_tower_range(before, false)
	ctx["scene"].queue_free()
	await process_frame
	if not correct:
		printerr("FAIL tower_range_preview: wrong radius for preview, selection, or cancellation")
	return 0 if correct else 1


func _test_tower_upgrade_purchase_and_save() -> int:
	print("-- test_tower_upgrade_purchase_and_save")
	var ctx := await _boot_tower_scene()
	var anchor: Variant = ctx["anchor"]
	if not anchor is Vector2i:
		ctx["scene"].queue_free()
		return 1
	var world = ctx["world"]
	var inventory: Inventory = ctx["inventory"]
	var tower := StructurePlacer.load_named(DefenseStats.WOOD)
	var id: int = world.place_structure(tower, anchor, 1)
	var health: BuildingHealth = ctx["scene"].get_node("World/BuildingHealth")
	var upgrades: DefenseUpgrades = ctx["scene"].get_node("World/DefenseUpgrades")
	var guns: TowerGuns = ctx["scene"].get_node("World/TowerGuns")
	inventory.add(Inventory.WOOD, 20)
	inventory.add(Inventory.STONE, 20)
	health.host_damage(id, 3, 2)
	inventory.record_peer_credit(2, Vector2i(30, 24))
	var correct := not upgrades.host_upgrade(id, 2, 1) and not upgrades.upgrade(id, 2)
	correct = upgrades.upgrade(id, 1) and correct
	correct = not upgrades.upgrade(id, 1) and not upgrades.upgrade(id, 2) and correct
	correct = correct and BuildCosts.balance(inventory) == Vector2i(10, 12)
	correct = correct and health.hp(id) == 57 and health.max_hp(id) == 60
	correct = correct and guns.firing_range(DefenseStats.WOOD, 1) == 168.0
	inventory.add(Inventory.WOOD, 10)
	inventory.add(Inventory.STONE, 4)
	correct = upgrades.upgrade(id, 2) and correct
	correct = correct and BuildCosts.balance(inventory) == Vector2i.ZERO
	correct = correct and health.hp(id) == 101 and health.max_hp(id) == 104
	correct = correct and guns.firing_range(DefenseStats.WOOD, 2) == 200.0
	inventory.restore_balance(Vector2i(1020, 816))
	for upgrade in range(3, 15):
		correct = upgrades.upgrade(id, upgrade) and correct
	correct = correct and BuildCosts.balance(inventory) == Vector2i.ZERO
	inventory.restore_balance(Vector2i(150, 120))
	correct = not upgrades.upgrade(id, 15) and correct
	correct = correct and BuildCosts.balance(inventory) == Vector2i(150, 120)
	correct = correct and health.hp(id) == 389 and health.max_hp(id) == 392
	correct = correct and guns.firing_range(DefenseStats.WOOD, 14) == 296.0
	var params: MapGenParams = ctx["params"]
	var snapshot := WorldSave.new(params)
	snapshot.structures = StructureSaves.to_changes(world)
	var file := MapSave.save_world(snapshot, "tower_upgrade_round_trip")
	var loaded: WorldSave = MapSave.load_world(file["path"]).get("world")
	DirAccess.remove_absolute(file["path"])
	world.apply_map_params(params)
	if loaded != null:
		StructureSaves.restore(loaded.structures, world)
	await process_frame
	var placement: Dictionary = world.structure_placement_at(anchor)
	var marker := world.find_child("LevelMarker", true, false) as Label
	correct = correct and placement.get("upgrade_level") == 14 and placement.get("hp") == 389
	correct = correct and health.max_hp(placement.get("id", 0)) == 392
	correct = correct and marker != null and marker.text == "Lv 15"
	ctx["scene"].queue_free()
	await process_frame
	if not correct:
		printerr(
			"FAIL tower_upgrade_purchase_and_save: cost, refusal, range, health or saved level"
		)
	return 0 if correct else 1


func _test_legacy_ballista_restores_as_upgraded_tower() -> int:
	var ctx := await _boot_tower_scene()
	var anchor: Variant = ctx["anchor"]
	if not anchor is Vector2i:
		ctx["scene"].queue_free()
		return 1
	var world = ctx["world"]
	var params: MapGenParams = ctx["params"]
	var snapshot := WorldSave.new(params)
	snapshot.structures = {
		WorldSave.chunk_key(anchor):
		{
			WorldSave.cell_key(anchor):
			{"structure": "tower_ballista", "owner": 2, "order": 1, "hp": 78}
		}
	}
	var saved := MapSave.save_world(snapshot, "legacy_ballista")
	var correct := false
	if saved["error"].is_empty():
		var loaded: WorldSave = MapSave.load_world(saved["path"]).get("world")
		DirAccess.remove_absolute(saved["path"])
		if loaded != null:
			world.apply_map_params(params)
			StructureSaves.restore(loaded.structures, world)
			var placement: Dictionary = world.structure_placement_at(anchor)
			correct = (
				placement.get("name") == DefenseStats.WOOD
				and placement.get("owner") == 2
				and placement.get("upgrade_level") == 2
				and placement.get("hp") == 78
			)
	world.replace_structures([["tower_ballista", 2, anchor]])
	var restored: Dictionary = world.structure_placement_at(anchor)
	correct = (
		correct
		and restored.get("name") == DefenseStats.WOOD
		and restored.get("upgrade_level") == 2
		and restored.get("hp") == 64
	)
	ctx["scene"].queue_free()
	await process_frame
	if not correct:
		printerr("FAIL legacy_ballista_restores_as_upgraded_tower: kind, owner, level or health")
	return 0 if correct else 1


func _test_build_tower_preview_matches_commit() -> int:
	## Green footprint and cost 24 match what commit places; red when refused.
	## Time cost: about 0.5 s in tools/verify.sh (~2.2 s alone with --only=).
	print("-- test_build_tower_preview_matches_commit")
	var fail := 0
	var ctx := await _boot_tower_scene()
	var anchor: Variant = ctx["anchor"]
	if anchor == null:
		printerr("FAIL build_tower_preview_matches_commit: no clear anchor")
		ctx["scene"].queue_free()
		await process_frame
		return 1
	var interaction: Interaction = ctx["interaction"]
	var inventory: Inventory = ctx["inventory"]
	var world = ctx["world"]
	inventory.add(Inventory.WOOD, 24)
	interaction.set_mode(Interaction.Mode.INTERACT)
	interaction.build.set_tool(BuildPlacement.Tool.TOWER)
	var vp := _cell_vp(interaction, world, anchor)
	interaction.build.update_preview(vp, vp)
	var s: Structure = StructurePlacer.load_named("tower_wood")
	var foot: Array = StructurePlacer.footprint(s, anchor).keys()
	if (
		interaction.build.cells.size() != foot.size()
		or not interaction.build.cell_ok.all(func(ok: bool) -> bool: return ok)
		or interaction.build.cost != 24
		or not interaction.build.reasons.is_empty()
	):
		printerr(
			(
				"FAIL build_tower_preview_matches_commit: cells %s ok %s cost %d reasons %s"
				% [
					interaction.build.cells,
					interaction.build.cell_ok,
					interaction.build.cost,
					interaction.build.reasons
				]
			)
		)
		fail += 1
	if not interaction.build.commit():
		printerr("FAIL build_tower_preview_matches_commit: commit false")
		fail += 1
	if world.placed_structures().is_empty() or inventory.count_of(Inventory.WOOD) != 0:
		printerr(
			(
				"FAIL build_tower_preview_matches_commit: after commit structs %s wood %d"
				% [world.placed_structures(), inventory.count_of(Inventory.WOOD)]
			)
		)
		fail += 1
	# Zero wood: all red, cost 0, refusal.
	inventory.add(Inventory.WOOD, 0)
	var clear2: Variant = null
	for cell: Vector2i in world.get_used_cells(0):
		var cells: Array = StructurePlacer.footprint(s, cell).keys()
		if cells.all(
			func(c): return world.predicted_clear(c) and not world._structures.has_cell(c)
		):
			clear2 = cell
			break
	if clear2 != null:
		var vp2 := _cell_vp(interaction, world, clear2)
		interaction.build.set_tool(BuildPlacement.Tool.TOWER)
		interaction.build.update_preview(vp2, vp2)
		if (
			interaction.build.cell_ok.any(func(ok: bool) -> bool: return ok)
			or interaction.build.cost != 0
			or ConstructionPlacer.NOT_ENOUGH_WOOD not in interaction.build.reasons
		):
			printerr(
				(
					"FAIL build_tower_preview_matches_commit: zero wood ok=%s cost=%d reasons=%s"
					% [interaction.build.cell_ok, interaction.build.cost, interaction.build.reasons]
				)
			)
			fail += 1
	ctx["scene"].queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_build_tower_preview_matches_commit")
	return fail


func _test_build_tower_drag_places_and_demolish_taps() -> int:
	## Tower commits a relative drag. Demolish commits only an absolute tap.
	print("-- test_build_tower_drag_places_and_demolish_taps")
	var fail := 0
	var ctx := await _boot_tower_scene()
	var anchor: Variant = ctx["anchor"]
	if anchor == null:
		printerr("FAIL build_tower_tap_places: no clear anchor")
		ctx["scene"].queue_free()
		await process_frame
		return 1
	var interaction: Interaction = ctx["interaction"]
	var inventory: Inventory = ctx["inventory"]
	var world = ctx["world"]
	var scene = ctx["scene"]
	interaction.set_mode(Interaction.Mode.INTERACT)
	interaction.build.set_tool(BuildPlacement.Tool.TOWER)
	var viewport: Viewport = scene.get_viewport()
	var middle := viewport.get_visible_rect().get_center()
	var center_cell: Vector2i = world.local_to_map(world.to_local(interaction.to_world(middle)))
	var target := _cell_vp(interaction, world, anchor)
	var finger := middle + Vector2(0, -60)
	var end := finger + target - _cell_vp(interaction, world, center_cell)
	var drag := InputEventScreenDrag.new()
	drag.position = end
	drag.relative = end - finger
	_tower_touch(viewport, finger, true)
	viewport.push_input(drag, true)
	_tower_touch(viewport, end, false)
	if (
		interaction.mode != Interaction.Mode.INTERACT
		or interaction.build.tool != BuildPlacement.Tool.TOWER
		or not world.placed_structures().is_empty()
	):
		printerr("FAIL tower drag: unaffordable placement did not leave Tower armed")
		fail += 1
	inventory.add(Inventory.WOOD, 24)
	for canceled in [true, false]:
		_tower_touch(viewport, finger, true)
		viewport.push_input(drag, true)
		_tower_touch(viewport, end, false, canceled)
		if (
			canceled
			and (
				not world.placed_structures().is_empty() or inventory.count_of(Inventory.WOOD) != 24
			)
		):
			printerr("FAIL tower drag: cancel placed a tower or spent wood")
			fail += 1
	await process_frame
	if world.placed_structures().is_empty() or inventory.count_of(Inventory.WOOD) != 0:
		printerr(
			(
				"FAIL build_tower_tap_places: structs %s wood %d"
				% [world.placed_structures(), inventory.count_of(Inventory.WOOD)]
			)
		)
		fail += 1
	if interaction.mode != Interaction.Mode.COMBAT or interaction.build.tracks_pointer():
		printerr("FAIL tower drag: successful placement did not return to combat")
		fail += 1
	interaction.set_mode(Interaction.Mode.INTERACT)
	interaction.build.set_tool(BuildPlacement.Tool.DEMOLISH)
	if not interaction.build.cells.is_empty():
		printerr("FAIL demolish tap: selecting the tool showed a preview")
		fail += 1
	_tower_touch(viewport, target, true)
	if not interaction.build.cells.has(anchor) or interaction.build.cost != 12:
		printerr("FAIL demolish tap: expected the tapped tower and its refund")
		fail += 1
	drag.position = target + Vector2(30, 0)
	drag.relative = Vector2(30, 0)
	viewport.push_input(drag, true)
	_tower_touch(viewport, drag.position, false)
	if world.placed_structures().is_empty():
		printerr("FAIL demolish tap: a drag removed the tower")
		fail += 1
	_tower_touch(viewport, target, true)
	_tower_touch(viewport, target, false)
	if not world.placed_structures().is_empty() or inventory.count_of(Inventory.WOOD) != 12:
		printerr("FAIL demolish tap: the tap did not remove the tower and refund 12 wood")
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_build_tower_drag_places_and_demolish_taps")
	return fail


func _tower_touch(viewport: Viewport, point: Vector2, pressed: bool, canceled := false) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = pressed
	touch.canceled = canceled
	viewport.push_input(touch, true)


func _test_build_tower_out_of_reach() -> int:
	## A clear tower anchor beyond reach is red with the correct reason,
	## costs zero and cannot commit; moving into reach re-enables placement.
	print("-- test_build_tower_out_of_reach")
	var ctx := await _boot_tower_scene()
	if ctx["anchor"] == null:
		printerr("FAIL build_tower_out_of_reach: no clear anchor")
		ctx["scene"].queue_free()
		await process_frame
		return 1
	var fail := 0
	var interaction: Interaction = ctx["interaction"]
	var inventory: Inventory = ctx["inventory"]
	var world = ctx["world"]
	var player = ctx["player"]
	var anchor: Vector2i = ctx["anchor"]
	var near: Vector2 = player.position
	inventory.add(Inventory.WOOD, 24)
	interaction.set_mode(Interaction.Mode.INTERACT)
	interaction.build.set_tool(BuildPlacement.Tool.TOWER)
	# Keep terrain and inventory valid: only the anchor's reach changes.
	player.position = world.to_global(world.map_to_local(anchor + Vector2i(0, 10)))
	var vp := _cell_vp(interaction, world, anchor)
	interaction.build.update_preview(vp, vp)
	if (
		interaction.in_reach(anchor)
		or interaction.build.reasons != ["out of reach"]
		or interaction.build.cell_ok.any(func(ok: bool) -> bool: return ok)
		or interaction.build.cost != 0
	):
		printerr(
			(
				"FAIL build_tower_out_of_reach: reasons %s, ok %s, cost %d"
				% [interaction.build.reasons, interaction.build.cell_ok, interaction.build.cost]
			)
		)
		fail += 1
	if (
		interaction.build.commit()
		or inventory.count_of(Inventory.WOOD) != 24
		or not world.placed_structures().is_empty()
	):
		printerr("FAIL build_tower_out_of_reach: refused tower placed or spent wood")
		fail += 1
	player.position = near
	vp = _cell_vp(interaction, world, anchor)
	interaction.build.update_preview(vp, vp)
	if (
		not interaction.build.reasons.is_empty()
		or interaction.build.cost != 24
		or not interaction.build.cell_ok.all(func(ok: bool) -> bool: return ok)
	):
		printerr(
			"FAIL build_tower_out_of_reach: moving into reach did not restore the green preview"
		)
		fail += 1
	ctx["scene"].queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_build_tower_out_of_reach")
	return fail


func _test_construction_tower_footprint_stable() -> int:
	## Moving the preview across anchors preserves the footprint used to place the tower.
	print("-- test_construction_tower_footprint_stable")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	world.set_process(false)
	var anchor: Variant = _clear_tower_site(world).get("anchor")
	if anchor == null:
		printerr("FAIL construction_tower_footprint_stable: no clear anchor")
		scene.queue_free()
		await process_frame
		return 1
	var placer := ConstructionPlacer.new(world)
	var foot := placer.tower_footprint(anchor)
	for offset in [Vector2i.LEFT, Vector2i.UP]:
		var at: Vector2i = anchor + offset
		var translated: Array[Vector2i] = []
		for cell: Vector2i in foot:
			translated.append(cell + offset)
		if placer.tower_footprint(at) != translated:
			printerr(
				"FAIL construction_tower_footprint_stable: footprint did not follow its anchor"
			)
			fail += 1
	var inventory: Inventory = scene.get_node("Inventory")
	inventory.add(Inventory.WOOD, 24)
	if (
		not placer.place(BuildCosts.TOWER, [anchor], inventory)
		or world.structure_placement_at(anchor).get("name") != "tower_wood"
		or inventory.count_of(Inventory.WOOD) != 0
		or foot != placer.tower_footprint(anchor)
	):
		printerr(
			"FAIL construction_tower_footprint_stable: placement or footprint changed after preview"
		)
		fail += 1
	scene.queue_free()
	await process_frame
	if fail == 0:
		print("PASS test_construction_tower_footprint_stable")
	return fail
