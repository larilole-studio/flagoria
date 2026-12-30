extends "res://tests/helpers/test_helpers.gd"
## Flag towers change hands (TowerCapture, #274). Each test places one
## tower_wood for the host (peer 1) and calls TowerCapture.tick by hand, so
## nothing depends on frame timing. DT is exact in binary: 40 ticks are
## exactly CAPTURE_TIME.

const DT := 0.125
const TICKS := 40  # CAPTURE_TIME / DT
const OwnedState := preload("res://Scripts/net/owned_state.gd")


func _tower(label: String) -> Dictionary:
	## {scene, world, capture, id, flag (cell), centre (px)} with a host-owned
	## tower_wood on clear land near the origin, or {} after a FAIL line.
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	var s: Structure = StructurePlacer.load_named("tower_wood")
	for sv in [11, 42, 99]:
		world.apply_map_params(_spawn_params(sv, 0.0))
		world.generate_chunk(Vector2(0, 0))
		for cell: Vector2i in world.get_used_cells(0):
			var cells: Array = StructurePlacer.footprint(s, cell).keys()
			if cells.all(
				func(c): return world.get_cell_source_id(0, c) != -1 and world.predicted_clear(c)
			):
				var id: int = world.place_structure(s, cell, 1)
				var flag: Vector2i = world._structures.towers()[id][0]
				return {
					"scene": scene,
					"world": world,
					"capture": scene.get_node("World/TowerCapture"),
					"id": id,
					"flag": flag,
					"centre": world.to_global(world.map_to_local(flag))
				}
	printerr("FAIL %s: no clear tower_wood spot near the origin on seeds 11, 42, 99" % label)
	scene.queue_free()
	return {}


func _player(t: Dictionary, peer: int, offset: Vector2) -> CharacterBody2D:
	## A bare living player body for `peer`, `offset` px from the flag centre.
	var body := _contact_player(t["scene"].get_node("World"))
	body.name = str(peer)
	body.global_position = t["centre"] + offset
	return body


func _mob(t: Dictionary, offset: Vector2) -> Mob:
	var mob: Mob = load("res://Mobs/mob.tscn").instantiate()
	mob.setup(MobCatalog.SLIME, t["centre"] + offset, 1)
	t["scene"].get_node("World/Mobs").add_child(mob)
	return mob


func _ticks(t: Dictionary, n: int) -> void:
	for i in n:
		t["capture"].tick(DT)


func _owner(t: Dictionary) -> int:
	return t["world"].placed_structures()[t["id"]]["owner"]


func _progress(t: Dictionary) -> float:
	return t["capture"].progress.get(t["id"], {"progress": 0.0})["progress"]


func _flag_drawn(t: Dictionary) -> Vector2i:
	return t["world"].get_cell_atlas_coords(1, t["flag"])


func _test_tower_capture_completes() -> int:
	## One other side alone inside the area (edge of the 32 px circle) takes
	## the tower in exactly CAPTURE_TIME: not one tick sooner, then the owner
	## is that peer and the flag is redrawn red. Outside the circle nothing
	## starts. Time cost: ~0.15 s.
	print("-- test_tower_capture_completes")
	var t := _tower("tower_capture_completes")
	if t.is_empty():
		return 1
	var fail := 0
	var p := _player(t, 2, Vector2(TowerCapture.CAPTURE_RADIUS + 2, 0))
	_ticks(t, 4)
	if _progress(t) != 0.0:
		printerr("FAIL tower_capture_completes: progress %s from outside the area" % _progress(t))
		fail += 1
	p.global_position = t["centre"] + Vector2(0, TowerCapture.CAPTURE_RADIUS - 1)
	_ticks(t, TICKS - 1)
	if _owner(t) != 1 or _progress(t) != TowerCapture.CAPTURE_TIME - DT:
		printerr(
			(
				"FAIL tower_capture_completes: after %s s owner %s progress %s"
				% [(TICKS - 1) * DT, _owner(t), _progress(t)]
			)
		)
		fail += 1
	_ticks(t, 1)
	var points: Points = t["scene"].get_node("Points")
	if (
		points.earned_of(2) != 0
		or _owner(t) != 2
		or _flag_drawn(t) != TileCatalog.PROP_FLAG_RED
		or t["capture"].progress.has(t["id"])
	):
		printerr(
			(
				"FAIL tower_capture_completes: after 5 s owner %s flag %s progress %s"
				% [_owner(t), _flag_drawn(t), t["capture"].progress]
			)
		)
		fail += 1
	t["scene"].queue_free()
	return fail


func _test_tower_capture_defender_pauses() -> int:
	## A living defender (the owner's side) inside pauses the progress, even
	## with the attacker still in. Time cost: ~0.15 s.
	print("-- test_tower_capture_defender_pauses")
	var t := _tower("tower_capture_defender_pauses")
	if t.is_empty():
		return 1
	var fail := 0
	_player(t, 2, Vector2(8, 0))
	_ticks(t, 16)
	_player(t, 1, Vector2(-8, 0))
	_ticks(t, TICKS)
	if _owner(t) != 1 or _progress(t) != 16 * DT:
		printerr(
			(
				"FAIL tower_capture_defender_pauses: owner %s progress %s, want 1 and %s"
				% [_owner(t), _progress(t), 16 * DT]
			)
		)
		fail += 1
	t["scene"].queue_free()
	return fail


func _test_tower_capture_drains_when_empty() -> int:
	## Progress drains at the capture rate once the area is empty, down to 0
	## (the entry goes). A different side first drains the old side's
	## progress, then builds its own. Time cost: ~0.15 s.
	print("-- test_tower_capture_drains_when_empty")
	var t := _tower("tower_capture_drains_when_empty")
	if t.is_empty():
		return 1
	var fail := 0
	var p := _player(t, 2, Vector2(8, 0))
	_ticks(t, 16)
	p.global_position = t["centre"] + Vector2(200, 0)
	_ticks(t, 8)
	if _progress(t) != 8 * DT:
		printerr(
			(
				"FAIL tower_capture_drains_when_empty: progress %s after 1 s empty, want %s"
				% [_progress(t), 8 * DT]
			)
		)
		fail += 1
	_ticks(t, 9)
	if t["capture"].progress.has(t["id"]):
		printerr("FAIL tower_capture_drains_when_empty: progress left %s" % t["capture"].progress)
		fail += 1
	p.global_position = t["centre"]
	_ticks(t, 8)
	p.global_position = t["centre"] + Vector2(200, 0)
	var q := _player(t, 3, Vector2(0, 8))
	_ticks(t, 4)
	if t["capture"].progress[t["id"]]["side"] != 2 or _progress(t) != 4 * DT:
		printerr(
			(
				"FAIL tower_capture_drains_when_empty: other side %s at %s, want 2's progress drained to %s"
				% [t["capture"].progress[t["id"]]["side"], _progress(t), 4 * DT]
			)
		)
		fail += 1
	_ticks(t, 6)
	if t["capture"].progress[t["id"]]["side"] != 3 or _progress(t) != 2 * DT:
		printerr(
			(
				"FAIL tower_capture_drains_when_empty: side 3 at %s, want its own %s"
				% [_progress(t), 2 * DT]
			)
		)
		fail += 1
	q.queue_free()
	t["scene"].queue_free()
	return fail


func _test_tower_capture_contested() -> int:
	## Two other sides inside (two peers, or a peer and a mob) freeze the
	## progress. Time cost: ~0.15 s.
	print("-- test_tower_capture_contested")
	var t := _tower("tower_capture_contested")
	if t.is_empty():
		return 1
	var fail := 0
	_player(t, 2, Vector2(8, 0))
	_ticks(t, 8)
	var q := _player(t, 3, Vector2(-8, 0))
	_ticks(t, TICKS)
	if _progress(t) != 8 * DT or _owner(t) != 1:
		printerr(
			(
				"FAIL tower_capture_contested: two peers left progress %s owner %s"
				% [_progress(t), _owner(t)]
			)
		)
		fail += 1
	q.free()
	_mob(t, Vector2(0, -8))
	_ticks(t, TICKS)
	if _progress(t) != 8 * DT or _owner(t) != 1:
		printerr(
			(
				"FAIL tower_capture_contested: peer and mob left progress %s owner %s"
				% [_progress(t), _owner(t)]
			)
		)
		fail += 1
	t["scene"].queue_free()
	return fail


func _test_tower_capture_dead_players() -> int:
	## A dead player inside counts for no side: it neither captures nor
	## defends. Time cost: ~0.15 s.
	print("-- test_tower_capture_dead_players")
	var t := _tower("tower_capture_dead_players")
	if t.is_empty():
		return 1
	var fail := 0
	var p := _player(t, 2, Vector2(8, 0))
	p.get_node("Health").health = 0
	_ticks(t, TICKS)
	if _progress(t) != 0.0 or _owner(t) != 1:
		printerr(
			(
				"FAIL tower_capture_dead_players: dead attacker made progress %s owner %s"
				% [_progress(t), _owner(t)]
			)
		)
		fail += 1
	p.get_node("Health").health = p.get_node("Health").max_health
	var d := _player(t, 1, Vector2(-8, 0))
	d.get_node("Health").health = 0
	_ticks(t, 8)
	if _progress(t) != 8 * DT:
		printerr("FAIL tower_capture_dead_players: a dead defender paused it at %s" % _progress(t))
		fail += 1
	t["scene"].queue_free()
	return fail


func _test_tower_capture_mob() -> int:
	## A mob standing in the area takes the tower for the mobs (purple flag);
	## a dying mob does not count. Time cost: ~0.15 s.
	print("-- test_tower_capture_mob")
	var t := _tower("tower_capture_mob")
	if t.is_empty():
		return 1
	var fail := 0
	var mob := _mob(t, Vector2(0, 8))
	mob.state = Mob.State.DYING
	_ticks(t, 8)
	if _progress(t) != 0.0:
		printerr("FAIL tower_capture_mob: a dying mob made progress %s" % _progress(t))
		fail += 1
	mob.state = Mob.State.IDLE
	_ticks(t, TICKS)
	if _owner(t) != StructurePlacer.OWNER_MOBS or _flag_drawn(t) != TileCatalog.PROP_FLAG_MOBS:
		printerr("FAIL tower_capture_mob: owner %s flag %s" % [_owner(t), _flag_drawn(t)])
		fail += 1
	t["scene"].queue_free()
	return fail


func _test_tower_capture_changes_owner_and_flag_only() -> int:
	## A capture changes the placement's owner and its flag cell, nothing
	## else: every other footprint cell on every layer, the name and the
	## anchor stay; predict_cell gives the new flag. The new owner is kept
	## where placements are copied today (to_sync -> replace_from_host, the
	## list a joining peer gets); saving placements to disk is #42.
	## Time cost: ~0.15 s.
	print("-- test_tower_capture_changes_owner_and_flag_only")
	var t := _tower("tower_capture_changes_owner_and_flag_only")
	if t.is_empty():
		return 1
	var fail := 0
	var world = t["world"]
	var before: Dictionary = world.placed_structures()[t["id"]]
	var anchor: Vector2i = before["anchor"]
	var cells := {}
	for c: Vector2i in StructurePlacer.footprint(StructurePlacer.load_named("tower_wood"), anchor):
		cells[c] = [
			world.get_cell_atlas_coords(0, c),
			world.get_cell_atlas_coords(1, c),
			world.get_cell_atlas_coords(world.GROUND_DECOR_LAYER, c)
		]
	_mob(t, Vector2(0, 8))
	_ticks(t, TICKS)
	var after: Dictionary = world.placed_structures()[t["id"]]
	if (
		after["owner"] != StructurePlacer.OWNER_MOBS
		or after["name"] != before["name"]
		or after["anchor"] != anchor
	):
		printerr(
			"FAIL tower_capture_changes_owner_and_flag_only: placement %s, was %s" % [after, before]
		)
		fail += 1
	for c: Vector2i in cells:
		var now := [
			world.get_cell_atlas_coords(0, c),
			world.get_cell_atlas_coords(1, c),
			world.get_cell_atlas_coords(world.GROUND_DECOR_LAYER, c)
		]
		var want: Array = cells[c].duplicate()
		if c == t["flag"]:
			want[1] = TileCatalog.PROP_FLAG_MOBS
		if now != want:
			printerr(
				(
					"FAIL tower_capture_changes_owner_and_flag_only: %s now %s, want %s"
					% [c, now, want]
				)
			)
			fail += 1
	if world.predict_cell(t["flag"])[1] != TileCatalog.PROP_FLAG_MOBS:
		printerr(
			(
				"FAIL tower_capture_changes_owner_and_flag_only: predict_cell gives %s"
				% [world.predict_cell(t["flag"])]
			)
		)
		fail += 1
	var list: Array = world.structures_for_sync()
	world.replace_structures(list)
	var flag_after: Vector2i = world._structures.towers()[t["id"]][0]
	if (
		world.placed_structures()[t["id"]]["owner"] != StructurePlacer.OWNER_MOBS
		or world._structures.object_at(flag_after) != TileCatalog.PROP_FLAG_MOBS
	):
		printerr(
			(
				"FAIL tower_capture_changes_owner_and_flag_only: after replace_structures %s"
				% [world.placed_structures()]
			)
		)
		fail += 1
	t["scene"].queue_free()
	return fail


func _test_tower_capture_off_in_multiplayer() -> int:
	## A connecting client does not advance a tower. The host does, and sends
	## the result (#497, test_tower_capture_two_players). Back offline the
	## client runs again. Time cost: ~0.15 s.
	print("-- test_tower_capture_off_in_multiplayer")
	var t := _tower("tower_capture_off_in_multiplayer")
	if t.is_empty():
		return 1
	var fail := 0
	_player(t, 2, Vector2(8, 0))
	var path: NodePath = t["capture"].get_path()
	var api := SceneMultiplayer.new()
	set_multiplayer(api, path)
	var peer := ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", _free_udp_port())
	api.multiplayer_peer = peer
	_ticks(t, TICKS)
	if _progress(t) != 0.0 or _owner(t) != 1:
		printerr(
			(
				"FAIL tower_capture_off_in_multiplayer: progress %s owner %s"
				% [_progress(t), _owner(t)]
			)
		)
		fail += 1
	peer.close()
	set_multiplayer(null, path)
	_ticks(t, 1)
	if _progress(t) != DT:
		printerr("FAIL tower_capture_off_in_multiplayer: offline again progress %s" % _progress(t))
		fail += 1
	t["scene"].queue_free()
	return fail


func _test_start_castle_requires_breach() -> int:
	print("-- test_start_castle_requires_breach")
	var scene := mount_main_scene()
	var world = scene.get_node("World/worldMap")
	var capture: TowerCapture = scene.get_node("World/TowerCapture")
	var health: BuildingHealth = scene.get_node("World/BuildingHealth")
	var anchor := Vector2i(18, 24)
	var flag := anchor
	world.apply_map_params(_spawn_params(11, 0.0))
	world.generate_chunk(world.map_to_local(flag))
	world.replace_structures([["castle", 1, anchor, 0, 1, true]])
	capture.set_physics_process(false)
	var attacker := _contact_player(scene.get_node("World"))
	attacker.name = "2"
	attacker.position = world.map_to_local(anchor + Vector2i(0, 2))
	capture.tick(2.0)
	var ok: bool = (
		capture.progress.is_empty()
		and health.hp(1) == 60
		and world.predict_cell(flag)[1] == TileCatalog.WALL_GATE_H
	)
	health.host_damage(1, 60, 2)
	ok = ok and health.hp(1) == 0 and not world.is_clear_ground(flag)
	capture.tick(2.0)
	ok = ok and capture.progress.get(1, {}).get("progress") == 2.0
	var defender := _contact_player(scene.get_node("World"))
	defender.name = "1"
	defender.position = world.map_to_local(anchor + Vector2i.DOWN)
	capture.tick(5.0)
	ok = ok and capture.progress.get(1, {}).get("progress") == 2.0
	defender.position = world.map_to_local(anchor + Vector2i(0, 3))
	capture.tick(3.0)
	ok = ok and health.hp(1) == 60 and world.structure_placement_at(flag)["owner"] == 2
	ok = ok and not world.is_clear_ground(flag)
	capture.tick(3.0)
	ok = ok and capture.progress.is_empty()
	scene.queue_free()
	await process_frame
	if ok:
		print("PASS test_start_castle_requires_breach")
	else:
		printerr("FAIL start_castle_requires_breach: progress, ownership or restored HP mismatch")
	return 0 if ok else 1


func _test_offline_home_siege() -> int:
	print("-- test_offline_home_siege")
	var scene := mount_main_scene()
	var world: TileMap = scene.get_node("World/worldMap")
	var capture: TowerCapture = scene.get_node("World/TowerCapture")
	var health: BuildingHealth = scene.get_node("World/BuildingHealth")
	var sieges: SiegeWindows = scene.get_node("World/SiegeWindows")
	var dormant := OwnedState.FIRST_DORMANT_OWNER
	var anchor := Vector2i(18, 24)
	var outpost := anchor + Vector2i(12, 0)
	world.apply_map_params(_spawn_params(11, 0.0))
	world.generate_chunk(world.map_to_local(anchor))
	(
		world
		. replace_structures(
			[
				["castle", dormant, anchor, 0, 1, true],
				["castle", dormant, outpost, 0, 2, false],
			]
		)
	)
	capture.set_physics_process(false)
	var attacker := _contact_player(scene.get_node("World"))
	attacker.name = "2"
	attacker.position = world.map_to_local(outpost + Vector2i(0, 2))
	var before := DayNight.match_seconds
	DayNight.match_seconds = 100.0
	var ok := not health.host_damage(1, 60, 2)
	ok = not health.host_damage(1, 60, StructurePlacer.OWNER_MOBS) and ok
	ok = health.hp(1) == 60 and not sieges.is_active(anchor) and ok
	capture.tick(5.0)
	ok = world.structure_placement_at(outpost).get("owner") == 2 and ok
	attacker.position = world.map_to_local(anchor + Vector2i(0, 2))
	OwnedState.rebind_world(scene.get_node("World"), dormant, 1)
	ok = health.host_damage(1, 1, 2) and sieges.remaining(anchor) == 1800.0 and ok
	OwnedState.rebind_world(scene.get_node("World"), 1, dormant)
	DayNight.match_seconds = 200.0
	ok = health.host_damage(1, 60, 2) and sieges.remaining(anchor) == 1700.0 and ok
	var saved := WorldSave.new()
	saved.siege_windows = sieges.save_state()
	var resumed := WorldSave.new()
	resumed.world_from_dict(JSON.parse_string(JSON.stringify(saved.world_to_dict())))
	sieges.restore(resumed.siege_windows)
	ok = health.hp(1) == 0 and sieges.remaining(anchor) == 1700.0 and ok
	DayNight.match_seconds = 1900.0
	capture.tick(5.0)
	ok = world.structure_placement_at(anchor).get("owner") == dormant and ok
	var defender := _contact_player(scene.get_node("World"))
	defender.name = "1"
	defender.position = world.map_to_local(anchor + Vector2i.DOWN)
	OwnedState.rebind_world(scene.get_node("World"), dormant, 1)
	ok = not sieges.host_declare(1, 2) and sieges.host_declare(1, 1) and ok
	OwnedState.rebind_world(scene.get_node("World"), 1, dormant)
	defender.position = world.map_to_local(anchor + Vector2i(0, 5))
	capture.tick(5.0)
	ok = world.structure_placement_at(anchor).get("owner") == 2 and health.hp(1) == 60 and ok
	ok = not sieges.is_active(anchor) and ok
	ok = health.host_damage(2, 1, 1) and sieges.is_active(outpost) and ok
	ok = world.remove_structure(2) and not sieges.is_active(outpost) and ok
	DayNight.match_seconds = before
	scene.queue_free()
	await process_frame
	if ok:
		print("PASS test_offline_home_siege")
	else:
		printerr("FAIL offline_home_siege: protection, declaration, persistence or capture")
	return 0 if ok else 1


func _test_offline_perimeter_raid_budget() -> int:
	print("-- test_offline_perimeter_raid_budget")
	var scene := mount_main_scene()
	var world: TileMap = scene.get_node("World/worldMap")
	var buildings: BuildingHealth = scene.get_node("World/BuildingHealth")
	var sieges: SiegeWindows = scene.get_node("World/SiegeWindows")
	var dormant := OwnedState.FIRST_DORMANT_OWNER
	var home := Vector2i(18, 24)
	var fragile := home + Vector2i(0, 3)
	var intact := fragile + Vector2i.RIGHT
	var field := home + Vector2i(0, 13)
	world.apply_map_params(_spawn_params(11, 0.0))
	world.generate_chunk(world.map_to_local(home))
	world.replace_structures([["castle", dormant, home, 0, 1, true]])
	(
		world
		. replace_wall_cells_from_host(
			[
				[fragile, dormant, false, 1, 1],
				[intact, dormant, false, 14, 1],
				[field, dormant, false, 1, 1],
			]
		)
	)
	var ok: bool = not buildings.host_raid_wall_damage(fragile) and world.wall_hp(fragile) == 1
	for i in 12:
		ok = buildings.host_raid_wall_damage(intact) and ok
	sieges.restore(sieges.save_state())
	ok = not buildings.host_raid_wall_damage(intact) and world.wall_hp(intact) == 2 and ok
	ok = buildings.host_raid_wall_damage(field) and not world.has_wall(field) and ok
	OwnedState.rebind_world(scene.get_node("World"), dormant, 1)
	OwnedState.rebind_world(scene.get_node("World"), 1, dormant)
	ok = buildings.host_raid_wall_damage(intact) and world.wall_hp(intact) == 1 and ok
	var defender := _contact_player(scene.get_node("World"))
	defender.name = "1"
	defender.position = world.map_to_local(home + Vector2i.DOWN)
	OwnedState.rebind_world(scene.get_node("World"), dormant, 1)
	ok = sieges.host_declare(1, 1) and ok
	OwnedState.rebind_world(scene.get_node("World"), 1, dormant)
	ok = buildings.host_raid_wall_damage(fragile) and not world.has_wall(fragile) and ok
	scene.queue_free()
	await process_frame
	if ok:
		print("PASS test_offline_perimeter_raid_budget")
	else:
		printerr("FAIL offline_perimeter_raid_budget: protection, cap or reset")
	return 0 if ok else 1


func _test_castle_conquest_host_alone() -> int:
	print("-- test_castle_conquest_host_alone")
	var scene := mount_main_scene()
	var world: TileMap = scene.get_node("World/worldMap")
	var capture: TowerCapture = scene.get_node("World/TowerCapture")
	var points: Points = scene.get_node("Points")
	var anchor := Vector2i(18, 24)
	world.apply_map_params(_spawn_params(11, 0.0))
	world.generate_chunk(world.map_to_local(anchor))
	world.replace_structures([["castle", 0, anchor, 0, 1]])
	var host := _contact_player(scene.get_node("World"))
	host.name = "1"
	host.position = world.map_to_local(anchor + Vector2i.DOWN)

	capture.tick(4.0)
	var ok := points.earned_of(1) == 0
	capture.tick(1.0)
	ok = ok and world.structure_placement_at(anchor).get("owner") == 1
	ok = ok and points.earned_of(1) == 25
	# Simulate losing the site before the host retakes it.
	world.replace_structures([["castle", -1, anchor, 0, 2]])
	capture.tick(5.0)
	ok = ok and world.structure_placement_at(anchor).get("owner") == 1
	ok = ok and points.earned_of(1) == 25
	scene.queue_free()
	await process_frame
	if ok:
		print("PASS test_castle_conquest_host_alone")
	else:
		printerr("FAIL castle_conquest_host_alone: first capture or repeat score mismatch")
	return 0 if ok else 1
