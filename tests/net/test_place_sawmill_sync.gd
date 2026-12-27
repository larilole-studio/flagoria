extends "res://tests/helpers/test_helpers.gd"

const STALE := Vector2i(19, -59)
const JOINER_SITE := Vector2i(20, -56)
const HOST_SITE := Vector2i(24, -50)

const RadialInput := preload("res://tests/helpers/radial_input.gd")


func _test_place_sawmill_sync() -> int:
	print("-- test_place_sawmill_sync")
	var port := _free_udp_port()
	var server_peer := ENetMultiplayerPeer.new()
	var client_peer := ENetMultiplayerPeer.new()
	if (
		port == 0
		or server_peer.create_server(port, 1) != OK
		or client_peer.create_client("127.0.0.1", port) != OK
	):
		printerr("FAIL sawmill_sync: could not start peers")
		return 1

	var host := mount_main_scene()
	host.name = "SawmillHost"
	var joiner := mount_main_scene()
	var server := SceneMultiplayer.new()
	var client := SceneMultiplayer.new()
	set_multiplayer(server, host.get_path())
	set_multiplayer(client, joiner.get_path())
	server.multiplayer_peer = server_peer
	client.multiplayer_peer = client_peer

	var ok := false
	if await _client_connected(server, client_peer):
		ok = await _build_on_both_peers(host, joiner, client.get_unique_id())
	else:
		printerr("FAIL sawmill_sync: joiner did not connect")

	client_peer.close()
	server_peer.close()
	set_multiplayer(null, joiner.get_path())
	set_multiplayer(null, host.get_path())
	joiner.queue_free()
	host.queue_free()
	await process_frame
	if ok:
		print("PASS test_place_sawmill_sync")
	return 0 if ok else 1


func _build_on_both_peers(host: Node, joiner: Node, joiner_id: int) -> bool:
	var host_requests: StructureRequests = host.get_node("World/StructureRequests")
	var joiner_requests: StructureRequests = joiner.get_node("World/StructureRequests")
	var host_map := host_requests.map
	var joiner_map := joiner_requests.map
	var params := _spawn_params(11, 0.003)
	host_map.apply_map_params(params)
	joiner_map.apply_map_params(params)
	for map: TileMap in [host_map, joiner_map]:
		for anchor in [STALE, JOINER_SITE, HOST_SITE]:
			var tree_cell: Vector2i = anchor + Vector2i.DOWN
			map.generate_chunk(map.map_to_local(tree_cell))
			map.set_cell(1, tree_cell, TileCatalog.SOURCE_ID, TileCatalog.TREE)

	var host_inventory := host_requests.inventory
	var joiner_inventory := joiner_requests.inventory
	host_inventory.add(Inventory.WOOD, 25)
	host_inventory.add(Inventory.STONE, 20)
	host_inventory.set_peer_balance(joiner_id, Vector2i(30, 22))
	joiner_inventory.add(Inventory.WOOD, 30)
	joiner_inventory.add(Inventory.STONE, 22)
	var joiner_position := host_requests.interaction.cell_center(STALE + Vector2i(0, 2))
	_add_body(host_requests.world, joiner_id, joiner_position)
	var host_body := _add_body(host_requests.world, 1, joiner_position)

	joiner_requests.interaction.bind(_add_body(joiner_requests.world, joiner_id, joiner_position))
	if not await _send_joiner_requests(joiner, joiner_requests, host_map):
		return false

	if not await wait_until(
		func() -> bool:
			return (
				not joiner_map.structure_placement_at(JOINER_SITE).is_empty()
				and joiner_requests.interaction.mode == Interaction.Mode.COMBAT
				and joiner_inventory.count_of(Inventory.STONE) <= 14
			),
		5000
	):
		printerr("FAIL sawmill_sync: joiner's valid sawmill did not replicate")
		return false
	if (
		host_map.structures_for_sync() != [["sawmill", joiner_id, JOINER_SITE]]
		or joiner_map.structures_for_sync() != host_map.structures_for_sync()
		or BuildCosts.balance(joiner_inventory) != Vector2i(30, 14)
		or BuildCosts.balance(host_inventory) != Vector2i(25, 20)
		or host_requests.demolish(JOINER_SITE)
	):
		printerr("FAIL sawmill_sync: stale request, joiner charge, replica or ownership")
		return false

	host_body.global_position = host_requests.interaction.cell_center(HOST_SITE + Vector2i.DOWN)
	if (
		not ConstructionPlacer.new(host_map).place(BuildCosts.SAWMILL, [HOST_SITE], host_inventory)
		or not await wait_until(
			func() -> bool: return not joiner_map.structure_placement_at(HOST_SITE).is_empty(), 5000
		)
		or (
			host_map.structures_for_sync()
			!= [["sawmill", joiner_id, JOINER_SITE], ["sawmill", 1, HOST_SITE]]
		)
		or joiner_map.structures_for_sync() != host_map.structures_for_sync()
		or BuildCosts.balance(host_inventory) != Vector2i(25, 12)
		or BuildCosts.balance(joiner_inventory) != Vector2i(30, 14)
	):
		printerr("FAIL sawmill_sync: host purchase or buyer-only charge")
		return false
	return await _check_cap(host_requests, joiner_requests, joiner_id)


func _check_cap(host: StructureRequests, joiner: StructureRequests, buyer: int) -> bool:
	const TWENTIETH := Vector2i(31, -60)
	const CAP_MESSAGE := "kingdom cap reached (20)"
	var rows := host.map.structures_for_sync(true)
	for i in range(18):
		rows.append(["sawmill", buyer, Vector2i(-25 + 4 * (i % 6), -45 + 4 * floori(i / 6.0))])
	for peer in [host, joiner]:
		if peer.map.replace_structures(rows) != 20:
			return false
	var joiner_placer := ConstructionPlacer.new(joiner.map)
	var host_body := host.world.get_node(str(buyer)) as Node2D
	var joiner_body := joiner.interaction.player
	host_body.global_position = host.interaction.cell_center(TWENTIETH + Vector2i.DOWN)
	joiner_body.global_position = host_body.global_position
	if (
		not joiner_placer.place(BuildCosts.SAWMILL, [TWENTIETH], joiner.inventory)
		or not await wait_until(
			func() -> bool:
				return (
					joiner.map.structure_placement_at(TWENTIETH).get("owner") == buyer
					and joiner.inventory.count_of(Inventory.STONE) == 6
				),
			5000
		)
	):
		printerr("FAIL sawmill_sync: twentieth sawmill did not replicate")
		return false

	var host_placer := ConstructionPlacer.new(host.map)
	var next: Variant = _open_sawmill_site(host_placer)
	if next == null:
		printerr("FAIL sawmill_sync: no clear site for the refused request")
		return false
	host_body.global_position = host.interaction.cell_center(next + Vector2i.DOWN)
	joiner_body.global_position = host_body.global_position
	host.inventory.set_peer_balance(buyer, Vector2i(30, 20))
	joiner.inventory.restore_balance(Vector2i(30, 20))
	joiner.interaction.set_mode(Interaction.Mode.INTERACT)
	joiner.interaction.build.set_tool(BuildPlacement.Tool.SAWMILL)
	_preview_sawmill(joiner.interaction, next)
	var build := joiner.interaction.build
	if (
		host_placer.prerequisite_refusals(BuildCosts.SAWMILL, buyer) != [CAP_MESSAGE]
		or build.reasons != [CAP_MESSAGE]
		or build.commit()
	):
		printerr(
			"FAIL sawmill_sync: peer preview ",
			build.reasons,
			" host geometry ",
			host_placer.can_place_geometry(BuildCosts.SAWMILL, [next]),
			" host cap ",
			host_placer.prerequisite_refusals(BuildCosts.SAWMILL, buyer)
		)
		return false

	# Submit through the request transport to check the authoritative refusal
	# even when a client sends a request its local preview would block.
	if (
		not joiner.place(BuildCosts.SAWMILL, [next])
		or not await wait_until(func() -> bool: return build.reasons == [CAP_MESSAGE], 5000)
	):
		printerr("FAIL sawmill_sync: host did not report the cap refusal")
		return false
	return (
		host.map.placed_structures().size() == 21
		and host.map.structures_for_sync(true) == joiner.map.structures_for_sync(true)
		and host.inventory.peer_balance(buyer) == Vector2i(30, 20)
		and BuildCosts.balance(joiner.inventory) == Vector2i(30, 20)
	)


func _open_sawmill_site(placer: ConstructionPlacer) -> Variant:
	for y in range(-65, -50):
		for x in range(25, 45):
			var cell := Vector2i(x, y)
			if placer.can_place_geometry(BuildCosts.SAWMILL, [cell]).is_empty():
				return cell
	return null


func _send_joiner_requests(
	joiner: Node, joiner_requests: StructureRequests, host_map: TileMap
) -> bool:
	var host_placer := ConstructionPlacer.new(host_map)
	var interaction := joiner_requests.interaction
	joiner.get_node("CanvasLayer2/MainMenu").hide()
	joiner.get_node("CanvasLayer1").show()
	var buildings: Button = joiner.get_node("CanvasLayer1/BuildingsButton")
	var radial: RadialMenu = joiner.get_node(BuildPlacement.RADIAL_PATH)
	buildings.set_pressed(true)
	var opened := radial.visible
	var sawmill := BuildToolRow.picker_tools().find(BuildPlacement.Tool.SAWMILL)
	var quote := radial.option_entry(sawmill).cost
	RadialInput.tap(root, radial, sawmill)
	var build := interaction.build
	var center := root.get_visible_rect().get_center()
	var center_cell := interaction.world_map.local_to_map(
		interaction.world_map.to_local(interaction.to_world(center))
	)
	if (
		not opened
		or quote != Vector2i(0, 8)
		or build.tool != BuildPlacement.Tool.SAWMILL
		or build.cells.size() != 6
		or not build.cells.has(center_cell)
	):
		printerr("FAIL sawmill_sync: joiner did not get a centered Sawmill preview")
		return false
	_preview_sawmill(interaction, STALE + Vector2i.LEFT)
	if (
		build.reasons != ["not adjacent to a tree"]
		or build.cell_ok.has(true)
		or build.commit()
		or BuildCosts.balance(joiner_requests.inventory) != Vector2i(30, 22)
	):
		printerr("FAIL sawmill_sync: joiner did not refuse the diagonal preview")
		return false

	_preview_sawmill(interaction, STALE)
	if (
		build.price != Vector2i(0, 8)
		or not host_placer.can_place_geometry(BuildCosts.SAWMILL, [STALE]).is_empty()
		or host_map.cut_choppable(STALE + Vector2i.DOWN) == null
		or host_map.has_tree(STALE + Vector2i.DOWN)
		or not build.commit()
	):
		printerr("FAIL sawmill_sync: could not submit the stale request")
		return false
	if (
		interaction.mode != Interaction.Mode.INTERACT
		or not await wait_until(
			func() -> bool: return build.reasons == ["not adjacent to a tree"], 5000
		)
		or interaction.mode != Interaction.Mode.INTERACT
		or build.tool != BuildPlacement.Tool.SAWMILL
	):
		printerr("FAIL sawmill_sync: host refusal did not leave the tool armed")
		return false
	_preview_sawmill(interaction, JOINER_SITE)
	if build.price != Vector2i(0, 8) or not build.commit():
		printerr("FAIL sawmill_sync: could not submit the valid request")
		return false
	return true


func _preview_sawmill(interaction: Interaction, anchor: Vector2i) -> void:
	var point := interaction.get_canvas_transform() * interaction.cell_center(anchor)
	interaction.build.update_preview(point, point)


func _add_body(world: Node2D, peer: int, where: Vector2) -> Node2D:
	var body := Node2D.new()
	body.name = str(peer)
	world.add_child(body)
	body.global_position = where
	return body
