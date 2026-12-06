extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11
## Train a soldier, spawn a slime beside it, capture the fight and the fall.

const STAND_OFFS := [
	Vector2i(0, 5),
	Vector2i(5, 0),
	Vector2i(-5, 0),
	Vector2i(0, -5),
	Vector2i(0, 4),
	Vector2i(4, 0),
	Vector2i(-4, 0),
	Vector2i(0, -4),
]


func run() -> void:
	step("start")
	if not await start_game():
		return
	var it: Interaction = current_scene.get_node(INTERACTION)
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	var peer: int = current_scene.multiplayer.get_unique_id()
	await grant_resources()
	await toggle_mode()
	await click("CanvasLayer1/BuildingsButton")
	it.build.set_tool(BuildPlacement.Tool.BARRACKS)
	var placer := ConstructionPlacer.new(map)
	var anchor: Variant = _find_anchor(map, placer)
	if anchor == null:
		printerr("soldier_fight: no anchor on this seed")
		done(false)
		return
	if not await _stand_near(it, map, placer, inventory, anchor):
		printerr("soldier_fight: could not reach anchor %s" % anchor)
		done(false)
		return
	step("barracks")
	var at := it.get_canvas_transform() * it.cell_center(anchor)
	it.build.update_preview(at, at)
	var placed := it.build.commit()
	for _i in 20:
		await physics_frame
	hero().global_position = map.to_global(map.map_to_local(anchor) + Vector2(0, 24))
	for _i in 20:
		await physics_frame
	var train_btn: Button = current_scene.get_node("CanvasLayer1/BarracksTrain/Rows/TrainButton")
	if not placed or not train_btn.is_visible_in_tree() or train_btn.disabled:
		printerr("training is unavailable next to the barracks")
		done(false)
		return
	await snapshot("train-ready")
	if not requests.host_train(peer, anchor):
		printerr("could not train at the barracks fixture")
		done(false)
		return
	for _i in 40:
		requests.advance(Tuning.value(&"soldiers.train_seconds") / 40.0)
		await physics_frame
	var hero_node := hero()
	var start := hero_node.global_position
	hero_node.global_position = start + Vector2(64, 0)
	for _i in 30:
		await physics_frame
	await snapshot("soldier-following")
	var soldier: Soldier = null
	for _i in 60:
		await physics_frame
		for child in requests.get_children():
			if child is Soldier and child.state != Soldier.State.DYING:
				soldier = child
				break
		if soldier != null:
			break
	if soldier == null:
		printerr("soldier_fight: no soldier to fight with")
		done(false)
		return
	soldier.set_order("hold")
	soldier._hold_pos = soldier.global_position
	(
		mobs
		. get_node("MultiplayerSpawner")
		. spawn(
			{
				"name": "mob_drive_fight",
				"type": MobCatalog.SLIME,
				"pos": soldier.global_position + Vector2(6, 0),
				"seed": 11,
			}
		)
	)
	for _i in 40:
		await physics_frame
	await snapshot("soldier-striking")
	var deadline := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		if soldier.state == Soldier.State.DYING:
			break
		var mob := mobs.get_node_or_null("mob_drive_fight") as Mob
		if mob == null or mob.state == Mob.State.DYING:
			break
	await snapshot("soldier-down")
	done(true)


func _find_anchor(map: TileMap, placer: ConstructionPlacer) -> Variant:
	var base: Vector2i = map.spawn_point + Vector2i(20, 2)
	for r in range(8, 56):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var cell := base + Vector2i(dx, dy)
				if (
					placer.can_place_geometry(BuildCosts.BARRACKS, [cell], 0).is_empty()
					and SoldierRequests.spawn_cell(map, cell, 0) != Vector2.INF
				):
					return cell
	return null


func _stand_near(
	it: Interaction,
	map: TileMap,
	placer: ConstructionPlacer,
	inventory: Inventory,
	anchor: Vector2i
) -> bool:
	var one: Array[Vector2i] = [anchor]
	for off: Vector2i in STAND_OFFS:
		hero().global_position = map.to_global(map.map_to_local(anchor + off))
		for i in 8:
			await process_frame
		if (
			it.in_reach(anchor)
			and (
				placer
				. can_place(BuildCosts.BARRACKS, one, inventory, it.build.footprint_rotation)
				. is_empty()
			)
		):
			return true
	return false
