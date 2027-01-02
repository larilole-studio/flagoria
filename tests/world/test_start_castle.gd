extends "res://tests/helpers/test_helpers.gd"
## Each player starts with one castle (structures/castle.txt, #271).

const PeerWorldFixture := preload("res://tests/helpers/peer_world_fixture.gd")

const CharacterWallDraw := preload("res://Scripts/world/character_wall_draw.gd")


func _check_castle(label: String, world, s: Structure) -> Dictionary:
	## {"fail": count, "front": the land cell outside the gate} for the one
	## castle on `world`: owned by the host, a solid plot on land, and a
	## capture point at the closed gate with clear land outside it.
	var out := {"fail": 0, "front": Vector2i.MAX}
	var listed: Dictionary = world.placed_structures()
	if listed.size() != 1:
		printerr(
			(
				"FAIL start_castle %s: %d placements, want one castle: %s"
				% [label, listed.size(), listed]
			)
		)
		out["fail"] += 1
		return out
	var entry: Dictionary = listed.values()[0]
	if entry["name"] != "castle" or entry["owner"] != 1 or entry.get("rotation", 0) != 0:
		printerr(
			"FAIL start_castle %s: placement %s, want the host's upright castle" % [label, entry]
		)
		out["fail"] += 1
	var anchor: Vector2i = entry["anchor"]
	for c: Vector2i in StructurePlacer.footprint(s, anchor):
		if not world.ground_is_walkable(world.predict_cell(c)[0]) or world.predicted_clear(c):
			printerr("FAIL start_castle %s: castle cell %s is not solid on land" % [label, c])
			out["fail"] += 1
			break
	var front := anchor + Vector2i.DOWN
	out["front"] = front
	if world.predict_cell(anchor)[1] != TileCatalog.WALL_GATE_H or not world.is_clear_ground(front):
		printerr("FAIL start_castle %s: expected a closed gate with clear land outside" % label)
		out["fail"] += 1
	var reach: int = world.reachable_clear_cells(front).size()
	if reach < world.SPAWN_MIN_REACHABLE:
		printerr(
			(
				"FAIL start_castle %s: the gate reaches %d clear cells, want %d"
				% [label, reach, world.SPAWN_MIN_REACHABLE]
			)
		)
		out["fail"] += 1
	return out


func _check_gate_fit(label: String, player: CharacterBody2D, front: Vector2i) -> int:
	await physics_frame
	await physics_frame
	var start := player.global_position
	if not player.test_move(Transform2D(0.0, start), Vector2(0, -16)):
		printerr(
			"FAIL start_castle %s: the player can walk into the closed gate at %s" % [label, front]
		)
		return 1
	return 0


func _test_start_castle() -> int:
	## Hosting a new world (alone) places the host's castle next to the
	## spawn on seeds 11, 42 and 99 and the player starts outside its gate,
	## where it also respawns. A spot taken by a player moves the search
	## outward. A dedicated server, with no player of its own, has none.
	print("-- test_start_castle")
	var s := StartCastle.structure()
	if s == null:
		printerr("FAIL start_castle: structures/castle.txt is missing or does not parse")
		return 1
	var fail := 0
	var biomes: float = MapGenParams.make_defaults().biome_frequency
	for sv in [11, 42, 99]:
		var scene = load("res://flagoria_main.tscn").instantiate()
		root.add_child(scene)
		var world = scene.get_node("World/worldMap")
		if PeerWorldFixture.open(scene, _spawn_params(sv, biomes), _free_udp_port()) != OK:
			printerr("FAIL start_castle seed %s: cannot host" % sv)
			fail += 1
		var me: int = scene.multiplayer.get_unique_id()
		scene.add_player(me)
		var got := _check_castle("seed %s" % sv, world, s)
		fail += got["fail"]
		var player = scene.get_node_or_null("World/%s" % me)
		var front_position: Vector2 = world.map_to_local(got["front"]) + Vector2(0, 3)
		if (
			player == null
			or player.position != front_position
			or world.resolve_player_spawn() != got["front"]
		):
			printerr(
				(
					"FAIL start_castle seed %s: player at %s, spawn %s, want the gate front %s"
					% [
						sv,
						player.position if player else null,
						world.resolve_player_spawn(),
						got["front"]
					]
				)
			)
			fail += 1
		elif player.spawn_position() != front_position:
			printerr(
				(
					"FAIL start_castle seed %s: respawn at %s, want the gate front"
					% [sv, player.spawn_position()]
				)
			)
			fail += 1
		else:
			fail += await _check_gate_fit("seed %s" % sv, player, got["front"])
		if sv == 11 and got["front"] != Vector2i.MAX:
			# Stand a player on the castle's gate: the next search starts
			# from the same spawn and must move outward.
			var first: Vector2i = world.placed_structures().values()[0]["anchor"]
			var origin: Vector2i = SpawnFinder.resolve_player_spawn(world)
			world.apply_map_params(_spawn_params(sv, biomes))
			player.position = world.map_to_local(first)
			if not world.place_start_castle(me):
				printerr("FAIL start_castle moved: no castle once the first spot is taken")
				fail += 1
			else:
				var moved := _check_castle("moved", world, s)
				fail += moved["fail"]
				var second: Vector2i = world.placed_structures().values()[0]["anchor"]
				if (
					second == first
					or (
						Vector2(moved["front"]).distance_to(origin)
						< Vector2(got["front"]).distance_to(origin)
					)
				):
					printerr(
						(
							"FAIL start_castle moved: castle at %s after %s, gate front %s nearer %s than %s"
							% [second, first, moved["front"], origin, got["front"]]
						)
					)
					fail += 1
		scene.session_peer.close()
		scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		scene.queue_free()
		await process_frame
	var dedicated = load("res://flagoria_main.tscn").instantiate()
	root.add_child(dedicated)
	if (
		dedicated.start_dedicated_server(_free_udp_port(), _spawn_params(11, biomes)) != OK
		or not dedicated.get_node("World/worldMap").placed_structures().is_empty()
	):
		printerr(
			(
				"FAIL start_castle: a dedicated server placed %s"
				% dedicated.get_node("World/worldMap").placed_structures()
			)
		)
		fail += 1
	dedicated.session_peer.close()
	dedicated.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	dedicated.queue_free()
	await process_frame
	MapGen.reset_to_defaults()
	if fail == 0:
		print("PASS test_start_castle")
	return fail


func _test_castle_tiles_require_structure_removal() -> int:
	var scene := mount_seeded_tree_world(49, 0.0)
	var world := scene.get_node("World/worldMap") as TileMap
	if not world.place_start_castle(1):
		scene.queue_free()
		printerr("FAIL castle tile guard: could not place the starting castle")
		return 1
	var gate: Vector2i = world.placed_structures().values()[0]["anchor"]
	world.generate_chunk(world.map_to_local(gate))
	world.update_internals()
	var fail := 0
	if world.get_cell_atlas_coords(1, gate) != TileCatalog.CASTLE_KEEP_SOLID:
		printerr("FAIL castle tile guard: fixture gate has no castle collision")
		fail += 1
	var character := Node2D.new()
	world.add_child(character)
	character.position = world.map_to_local(gate + Vector2i.DOWN) + Vector2(0, 3)
	world.erase_cell(1, gate)
	CharacterWallDraw.apply(character, world, Rect2(-8, -16, 16, 16))
	if character.z_index != world.get_layer_z_index(6) + 1:
		printerr("FAIL castle tile guard: erasing the gate sent the character behind the castle")
		fail += 1
	world.update_internals()
	await process_frame
	if world.get_cell_atlas_coords(1, gate) != TileCatalog.CASTLE_KEEP_SOLID:
		printerr("FAIL castle tile guard: raw tile erasure left a castle without gate collision")
		fail += 1
	world.replace_structures([])
	if (
		not world.placed_structures().is_empty()
		or world.get_cell_source_id(1, gate) != -1
		or world.get_cell_source_id(1, gate + Vector2i.UP) != -1
	):
		printerr("FAIL castle tile guard: clearing the structure left its gate collision")
		fail += 1
	scene.queue_free()
	if fail == 0:
		print("PASS test_castle_tiles_require_structure_removal")
	return fail
