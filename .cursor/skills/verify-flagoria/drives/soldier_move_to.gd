## fixture
extends "res://.cursor/skills/verify-flagoria/drives/command_soldiers.gd"
## launch: --seed 7
## Spawn a held soldier and issue Move to through the Orders disc.


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	await hold("ui_down", 8)
	await hold("ui_right", 38)
	await hold("ui_up", 22)
	if not await wait_until(func() -> bool: return hero().velocity.is_zero_approx(), 3.0):
		done(false)
		return
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var setup := _layout(map, origin)
	if setup.is_empty():
		printerr("move to: no clear formation near the spawn")
		done(false)
		return
	var start := map.to_global(map.map_to_local(setup[0]))
	var target := map.to_global(map.map_to_local(setup[3]))
	var soldier := requests.spawn_saved(
		{
			"name": "move_to",
			"owner": get_multiplayer().get_unique_id(),
			"pos": start,
			"order": "hold"
		}
	)
	await process_frame
	await process_frame

	step("arm Move to and ignore a short map tap")
	await _arm_move()
	var mode: SoldierMoveMode = current_scene.get_node(SoldierMoveMode.NODE_NAME)
	var banner := SoldierMoveMode.NODE_NAME + "/Banner"
	var at := map.get_global_transform_with_canvas() * map.map_to_local(setup[3])
	if (
		not _edge_control_is_clear(banner, at, false)
		or not _edge_control_is_clear(banner + "/Actions/Cancel", at, false)
	):
		done(false)
		return
	await tap_cell(setup[3])
	if not mode.active or soldier.order != "hold" or soldier.position != start:
		printerr(
			"move to: a short map tap changed armed, order, or position state: ",
			[mode.active, soldier.order, soldier.position],
			" expected ",
			[true, "hold", start]
		)
		done(false)
		return
	await snapshot("move-to-armed")

	step("cancel from the banner")
	await click(SoldierMoveMode.NODE_NAME + "/Banner/Actions/Cancel")
	if mode.active or soldier.order != "hold":
		printerr("move to: the Cancel button did not disarm")
		done(false)
		return

	step("long-press the map and show the destination marker")
	await _arm_move()
	await tap_cell(
		setup[3],
		func() -> void:
			await wait_until(func() -> bool: return soldier.order == "move", 1.5)
			await snapshot("move-to-marker")
	)
	var sent := not mode.active and soldier.move_target.is_equal_approx(target)
	var arrived := await wait_until(func() -> bool: return soldier.order == "hold", 5.0)
	done(sent and arrived and soldier.position.distance_to(target) < 1.0)


func _arm_move() -> void:
	await click("CanvasLayer1/SoldierOrderButton")
	var radial: RadialMenu = current_scene.get_node(SoldierOrderRadial.RADIAL_PATH)
	var index := SoldierOrderRadial.ORDERS.find("move")
	var at := root.get_final_transform() * radial.option_position(index)
	for pressed in [true, false, true, false]:
		_touch(at, pressed)
		Input.flush_buffered_events()
	await process_frame
