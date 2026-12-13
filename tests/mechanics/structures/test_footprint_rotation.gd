extends "res://tests/helpers/test_helpers.gd"
## Footprint structure rotation before placement (#493).


func _guard_post() -> Structure:
	return StructurePlacer.load_named("guard_post")


func _footprint_cells(structure: Structure, anchor: Vector2i, quarter_turns: int) -> Array:
	var placed := Structure.rotated(structure, quarter_turns)
	return StructurePlacer.footprint(placed, anchor).keys()


func _test_structure_rotation_four_turns() -> int:
	## guard_post (5x4) footprints differ for quarter turns 0–3; a full loop
	## returns the turn-0 footprint.
	print("-- test_structure_rotation_four_turns")
	var structure := _guard_post()
	if structure == null:
		printerr("FAIL structure_rotation_four_turns: guard_post missing")
		return 1
	var anchor := Vector2i(20, 20)
	var turn0: Array = _footprint_cells(structure, anchor, 0)
	var seen := {}
	for turn in 4:
		var foot: Array = _footprint_cells(structure, anchor, turn)
		if foot.size() != turn0.size():
			printerr(
				(
					"FAIL structure_rotation_four_turns: turn %d size %d, want %d"
					% [turn, foot.size(), turn0.size()]
				)
			)
			return 1
		seen[str(foot)] = true
	if seen.size() != 4:
		printerr(
			(
				"FAIL structure_rotation_four_turns: only %d distinct footprints in four turns"
				% seen.size()
			)
		)
		return 1
	var again: Array = _footprint_cells(structure, anchor, 4)
	if str(again) != str(turn0):
		printerr("FAIL structure_rotation_four_turns: turn 4 did not match turn 0")
		return 1
	print("PASS test_structure_rotation_four_turns")
	return 0


func _test_structure_rotation_blocked() -> int:
	## A rotated guard_post that overlaps its own unrotated footprint is refused.
	print("-- test_structure_rotation_blocked")
	var fail := 0
	var scene = mount_seeded_tree_world(42, 0.0)
	var world = scene.get_node("World/worldMap")
	var structure := _guard_post()
	var anchor: Variant = null
	for cell in world.get_used_cells(0):
		if world.can_place_structure(structure, cell).is_empty():
			anchor = cell
			break
	if anchor == null:
		printerr("FAIL structure_rotation_blocked: no anchor on seed 42")
		scene.queue_free()
		return 1
	var id: int = world.place_structure(structure, anchor, 1)
	if id <= 0:
		printerr("FAIL structure_rotation_blocked: place failed at %s" % anchor)
		scene.queue_free()
		return 1
	for turn in [1, 2, 3]:
		if world.can_place_structure(structure, anchor, turn).is_empty():
			printerr(
				(
					"FAIL structure_rotation_blocked: turn %d should refuse overlap at %s"
					% [turn, anchor]
				)
			)
			fail += 1
	scene.queue_free()
	if fail == 0:
		print("PASS test_structure_rotation_blocked")
	return fail


func _test_structure_rotation_save_roundtrip() -> int:
	## A rotated placement round-trips through StructureSaves.
	print("-- test_structure_rotation_save_roundtrip")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	scene.get_node("CanvasLayer2/MainMenu").hide()
	var world = scene.get_node("World/worldMap")
	world.set_process(false)
	var structure := _guard_post()
	var anchor: Variant = null
	for sv in [11, 42, 7, 99]:
		var params := _spawn_params(sv, 0.0)
		params.ensure_seeds()
		scene._apply_params_to_world(params)
		world.generate_chunk(Vector2(0, 0))
		for cell in world.get_used_cells(0):
			if world.can_place_structure(structure, cell, 1).is_empty():
				anchor = cell
				break
		if anchor != null:
			break
	if anchor == null:
		printerr("FAIL structure_rotation_save_roundtrip: no clear spot on seed 11")
		scene.queue_free()
		return 1
	if world.place_structure(structure, anchor, 1, 1) <= 0:
		printerr("FAIL structure_rotation_save_roundtrip: place at %s failed" % anchor)
		scene.queue_free()
		return 1
	var want: Array = world.structures_for_sync()
	var section: Dictionary = StructureSaves.to_changes(world)
	world._structures.clear()
	var placed := StructureSaves.restore(section, world)
	if placed != 1:
		printerr("FAIL structure_rotation_save_roundtrip: restore returned %s" % placed)
		fail += 1
	elif str(world.structures_for_sync()) != str(want):
		printerr(
			(
				"FAIL structure_rotation_save_roundtrip: want %s got %s"
				% [want, world.structures_for_sync()]
			)
		)
		fail += 1
	else:
		var p: Dictionary = world.placed_structures().values()[0]
		if int(p.get("rotation", 0)) != 1:
			printerr(
				"FAIL structure_rotation_save_roundtrip: rotation %s, want 1" % p.get("rotation")
			)
			fail += 1
	scene.queue_free()
	if fail == 0:
		print("PASS test_structure_rotation_save_roundtrip")
	return fail


func _test_structure_rotation_peer_request() -> int:
	print("-- test_structure_rotation_peer_request")
	var port := _free_udp_port()
	var server_peer := ENetMultiplayerPeer.new()
	var client_peer := ENetMultiplayerPeer.new()
	if (
		port == 0
		or server_peer.create_server(port, 1) != OK
		or client_peer.create_client("127.0.0.1", port) != OK
	):
		server_peer.close()
		client_peer.close()
		printerr("FAIL structure_rotation_peer_request: could not start peers")
		return 1
	var host := mount_main_scene()
	var joiner := mount_main_scene()
	var server := SceneMultiplayer.new()
	var client := SceneMultiplayer.new()
	set_multiplayer(server, host.get_path())
	set_multiplayer(client, joiner.get_path())
	server.multiplayer_peer = server_peer
	client.multiplayer_peer = client_peer

	var ok := false
	if await _client_connected(server, client_peer):
		ok = await _check_requested_turns(host, joiner, client.get_unique_id())
	else:
		printerr("FAIL structure_rotation_peer_request: peer did not connect")
	client_peer.close()
	server_peer.close()
	set_multiplayer(null, joiner.get_path())
	set_multiplayer(null, host.get_path())
	await free_ui_scene(joiner)
	await free_ui_scene(host)
	if ok:
		print("PASS test_structure_rotation_peer_request")
	return 0 if ok else 1


func _check_requested_turns(host: Node, joiner: Node, peer_id: int) -> bool:
	var host_requests: StructureRequests = host.get_node("World/StructureRequests")
	var joiner_requests: StructureRequests = joiner.get_node("World/StructureRequests")
	var params := _spawn_params(11, 0.003)
	var near := Vector2i(20, -56)
	for map in [host_requests.map, joiner_requests.map]:
		map.set_process(false)
		map.apply_map_params(params)
		map.generate_chunk(map.map_to_local(near))
		map.set_cell(1, Vector2i(19, -58), TileCatalog.SOURCE_ID, TileCatalog.TREE)

	joiner_requests.inventory.add(Inventory.WOOD, 200)
	joiner_requests.inventory.add(Inventory.STONE, 200)
	var builder := Node2D.new()
	builder.name = str(peer_id)
	host_requests.world.add_child(builder)
	var placer := ConstructionPlacer.new(host_requests.map)
	var cases := {&"mine": 0, &"sawmill": 0, &"castle": 0, &"barracks": 1, &"guard_post": 1}
	var ok := true
	for kind: StringName in cases:
		var want: int = cases[kind]
		var found := false
		for cell: Vector2i in host_requests.map.get_used_cells(0):
			if not placer.can_place_geometry(kind, [cell], want).is_empty():
				continue
			builder.global_position = host_requests.interaction.cell_center(cell)
			if not joiner_requests.place(kind, [cell], 1):
				break
			found = await wait_until(
				func() -> bool:
					return not joiner_requests.map.structure_placement_at(cell).is_empty(),
				1000
			)
			if found:
				for map in [host_requests.map, joiner_requests.map]:
					var entry: Dictionary = map.structure_placement_at(cell)
					if entry.get("name") != String(kind) or int(entry.get("rotation", 0)) != want:
						printerr(
							(
								"FAIL structure_rotation_peer_request: %s wanted turn %d, got %s"
								% [kind, want, entry]
							)
						)
						ok = false
			break
		if not found:
			printerr("FAIL structure_rotation_peer_request: no replicated placement for %s" % kind)
			ok = false
	return ok


func _test_structure_rotation_allowed_turns() -> int:
	print("-- test_structure_rotation_allowed_turns")
	for kind: StringName in [
		&"castle", &"mine", &"sawmill", &"tower", &"ballista", &"guard_post", &"barracks"
	]:
		var expected := [0] if kind in [&"castle", &"mine", &"sawmill"] else [0, 1, 2, 3]
		if FootprintOrientation.allowed_turns(kind) != expected:
			printerr("FAIL structure_rotation_allowed_turns: %s wanted %s" % [kind, expected])
			return 1
	print("PASS test_structure_rotation_allowed_turns")
	return 0


func _test_structure_rotation_legacy_save_and_join() -> int:
	print("-- test_structure_rotation_legacy_save_and_join")
	var scene := mount_main_scene()
	var world: TileMap = scene.get_node("World/worldMap")
	world.apply_map_params(_spawn_params(11, 0.003))
	world.generate_chunk(world.map_to_local(Vector2i(20, -56)))
	var legacy := {"castle": 1, "mine": 2, "sawmill": 3}
	var rows := []
	for kind: String in legacy:
		var structure := StructurePlacer.load_named(kind)
		var turns: int = legacy[kind]
		for cell: Vector2i in world.get_used_cells(0):
			if world.can_place_structure(structure, cell, turns).is_empty():
				if world.place_structure(structure, cell, 1, turns) > 0:
					rows.append([kind, 1, cell, turns])
				break

	var section := StructureSaves.to_changes(world)
	world.replace_structures([])
	var saved := StructureSaves.restore(section, world)
	var restored: Array = world.structures_for_sync()
	var synced: int = world.replace_structures(restored)
	var ok: bool = (
		rows.size() == 3
		and saved == 3
		and synced == 3
		and restored == rows
		and world.structures_for_sync() == rows
	)
	scene.queue_free()
	if ok:
		print("PASS test_structure_rotation_legacy_save_and_join")
	else:
		printerr(
			(
				"FAIL structure_rotation_legacy_save_and_join: wanted %s, restored %s"
				% [rows, restored]
			)
		)
	return 0 if ok else 1
