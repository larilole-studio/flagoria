extends "res://tests/helpers/probe_base.gd"
## One peer of a tower sync session (#497). Modes place, capture, watch, drive.
## Host: --host --save --port --out. Client: --port --out --mode [--shot].

const PLACE_REPLICATE_FRAMES := 12
const PLACE_FRAMES := 480
const PLACE_RESEND_EVERY := 15

var _refused_wood := -1
var _aside := false
var _shot := false
var _recaptured := false
var _capture_cues := 0
var _place_error := ""
var _demolition_stage := ""
var _demolition_origin := Vector2.ZERO
var _demolition_site := Vector2i.MAX
var _demolition_wall := Vector2i.MAX


func _run() -> void:
	var save := option("--save")
	var host := has_option("--host")
	var mode := option("--mode", "watch")
	var shot := option("--shot")
	if host and save == "":
		printerr("tower_sync_probe: needs --port, --out, --save with --host, and the main scene")
		quit(1)
		return
	var main = await open_game(host)
	if main == null:
		printerr("tower_sync_probe: needs --port, --out, --save with --host, and the main scene")
		quit(1)
		return
	main.get_node("CanvasLayer2/MainMenu").hide()
	main.get_node("World/TowerCapture").child_entered_tree.connect(_observe_capture_cue)
	if host:
		var error := host_saved_game(main, save)
		if error != "":
			printerr("tower_sync_probe: could not host %s: %s" % [save, error])
			quit(1)
			return
		if mode == "place" or mode == "capture":
			main.get_node("World/TowerCapture").set_physics_process(false)
			# Place mode awards flags once, with land score off so the total
			# stays the flags-held fallback. Discovery must not add points on top.
			LandScore.enabled = false
			main.get_node("World/LandScore").set_physics_process(false)
			main.get_node("FlagsHeldPoints").set_physics_process(false)
			main.get_node("Discovery").set_physics_process(false)
			for node in main.get_node("World/Mobs").get_children():
				if node is Mob:
					node.global_position = Vector2(100000, 100000)
		host_listening()
	else:
		await join_game(main)
	var world = main.get_node("World/worldMap")
	var phase := "idle"
	var flags_ticked := false
	var demolish_started := false
	var capture_done := false
	var capture_more_done := false
	var budget := WaitBudget.new(90000)
	while game_active(main, budget):
		if main.multiplayer == null:
			break
		var me: Node2D = main.get_node_or_null("World/" + str(main.multiplayer.get_unique_id()))
		var ready := main.world_params != null and me != null
		if not host and mode in ["place", "capture", "drive"] and phase == "idle" and ready:
			phase = "working"
			_place_error = await _do_place(main, world, me, mode)
			if mode != "place":
				_aside = _place_error == ""
			phase = "done"
		if host and mode == "place" and not flags_ticked and ready and _remote_tower(world):
			flags_ticked = true
			main.get_node("FlagsHeldPoints").tick()
		if mode == "place" and ready and not demolish_started:
			if host and FileAccess.file_exists(probe_out + ".demolish"):
				demolish_started = true
				_place_error = _place_host_tower(main, world, me)
		if not host and mode == "place" and phase == "done" and ready:
			_advance_demolition(main, world, me)
		if host and mode == "capture" and ready:
			if not capture_done and FileAccess.file_exists(probe_out + ".capture"):
				capture_done = true
				_scripted_ticks(main, world, FileAccess.get_file_as_string(probe_out + ".capture"))
			if (
				capture_done
				and not capture_more_done
				and FileAccess.file_exists(probe_out + ".capture_more")
			):
				capture_more_done = true
				_scripted_ticks(
					main, world, FileAccess.get_file_as_string(probe_out + ".capture_more")
				)
		if (
			not host
			and mode == "drive"
			and phase == "done"
			and not _shot
			and _tower_owner(world) == 1
		):
			_shot = await _save_view(shot)
		if (
			mode == "drive"
			and _shot
			and phase == "done"
			and FileAccess.file_exists(probe_out + ".recapture")
		):
			phase = "recapturing"
			root.get_node("DayNight").seek_phase("night")
			Input.action_press("ui_left")
		if phase == "recapturing" and _tower_owner(world) == main.multiplayer.get_unique_id():
			Input.action_release("ui_left")
			phase = "recaptured"
			_recaptured = await _save_view(shot.get_base_dir().path_join("client-recaptured.png"))
		if snapshot_due(main):
			_write(main, world, me)
		await process_frame
	finish(main, func() -> void: _write(main, world, local_player(main)))


func _save_view(path: String) -> bool:
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return true
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png(path) == OK


func _observe_capture_cue(node: Node) -> void:
	if (
		node is AudioStreamPlayer2D
		and node.bus == &"SFX"
		and node.playing
		and node.stream.resource_path.get_file() == "tower_capture_01.wav"
	):
		_capture_cues += 1
		if option("--mode") == "drive":
			print("VERIFY_STEP client-capture-cue-playing")


func _peer_id(main) -> String:
	if main == null or main.multiplayer == null:
		return ""
	return str(main.multiplayer.get_unique_id())


func _do_place(main, world, me: Node2D, mode: String) -> String:
	var interaction: Interaction = main.get_node("World/Interaction")
	var requests = main.get_node("World/StructureRequests")
	var inventory: Inventory = main.get_node("Inventory")
	var min_px := 180.0 if mode != "place" else 0.0
	var land: Variant = _search(
		world, func(cell: Vector2i) -> bool: return _tower_ok(world, cell, min_px)
	)
	if land == null:
		return "no clear tower anchor"
	await fund_fixture(main, Vector2i(24, 0))
	if mode == "place":
		var water: Variant = _search(
			world,
			func(cell: Vector2i) -> bool:
				return (
					world.predict_cell(cell)[0] == TileCatalog.WATER and not world.has_bridge(cell)
				)
		)
		if water == null:
			return "no water cell"
		me.global_position = interaction.cell_center(water) + Vector2(0, 48)
		await _wait(500)
		var before := inventory.count_of(Inventory.WOOD)
		var bad: Array[Vector2i] = [water]
		requests.place(BuildCosts.TOWER, bad)
		await _wait(700)
		_refused_wood = inventory.count_of(Inventory.WOOD)
		if _refused_wood != before:
			return "refused request spent wood (%d -> %d)" % [before, _refused_wood]
	me.global_position = interaction.cell_center(land) + Vector2(0, 48)
	# The host reach-rejects a request that arrives before this teleport
	# replicates, and a sent RPC is not retried. Wait a few physics frames
	# for the new position to start syncing, then resend until the tower
	# exists or a physics-frame deadline passes.
	var tree := me.get_tree()
	for _i in PLACE_REPLICATE_FRAMES:
		await tree.physics_frame
	var one: Array[Vector2i] = [land]
	var sent := false
	var frames := 0
	while frames < PLACE_FRAMES and _tower_owner(world) <= 0:
		if frames % PLACE_RESEND_EVERY == 0:
			if requests.place(BuildCosts.TOWER, one):
				sent = true
		await tree.physics_frame
		frames += 1
	if _tower_owner(world) <= 0:
		if not sent:
			return "place was not sent"
		return "tower was not applied after %d physics frames" % frames
	if mode != "place":
		var info := _tower_wood(world)
		me.global_position = interaction.cell_center(info["flag"]) + Vector2(48, 0)
		await _wait(300)
	return ""


func _place_host_tower(main, world, me: Node2D) -> String:
	var interaction: Interaction = main.get_node("World/Interaction")
	var requests: StructureRequests = main.get_node("World/StructureRequests")
	var peer: int = _tower_owner(world)
	var builder: Node2D = main.get_node("World/" + str(peer))
	var near := builder.global_position
	var anchor: Variant = _search(
		world,
		func(cell: Vector2i) -> bool:
			return (
				interaction.cell_center(cell).distance_to(near) <= Interaction.REACH
				and _tower_ok(world, cell, 0.0)
			)
	)
	if anchor == null:
		return "no reachable host tower anchor"
	me.global_position = near
	var inventory: Inventory = main.get_node("Inventory")
	inventory.add(Inventory.WOOD, 24)
	return "" if requests.host_place(BuildCosts.TOWER, [anchor], 1) else "host tower refused"


func _advance_demolition(main, world, me: Node2D) -> void:
	var requests: StructureRequests = main.get_node("World/StructureRequests")
	var interaction: Interaction = main.get_node("World/Interaction")
	var watch := option("--demolish-watch")
	var command := FileAccess.get_file_as_string(watch + ".step")
	var towers := _tower_anchors(world)
	var peer: int = main.multiplayer.get_unique_id()
	match [_demolition_stage, command]:
		["", _]:
			if not towers.has(1) or not towers.has(peer):
				return
			var placer := ConstructionPlacer.new(world)
			var tower_pos := interaction.cell_center(towers[peer])
			var land: Variant = _search(
				world,
				func(cell: Vector2i) -> bool:
					var distance := interaction.cell_center(cell).distance_to(tower_pos)
					return (
						distance > Interaction.REACH + Interaction.REACH_SLACK + 64
						and distance < Interaction.REACH + Interaction.REACH_SLACK + 144
						and placer.can_place_geometry(BuildCosts.BARRACKS, [cell]).is_empty()
						and world.is_clear_ground(cell + Vector2i.DOWN * 2)
					)
			)
			if land == null:
				_place_error = "no out-of-range barracks site"
				_demolition_stage = "failed"
				return
			_demolition_origin = me.global_position
			_demolition_site = land
			me.global_position = interaction.cell_center(land + Vector2i.DOWN * 2)
			_demolition_stage = "far"
		["far", "build"]:
			await fund_fixture(main, Vector2i(45, 24))
			requests.demolish(towers[peer])
			# Same reliable channel: applying the barracks proves the earlier
			# out-of-range request was handled before we read the balances.
			requests.place(BuildCosts.BARRACKS, [_demolition_site])
			_demolition_stage = "barracks"
		["barracks", "wall"]:
			var placer := ConstructionPlacer.new(world)
			var wall: Variant = _search(
				world,
				func(cell: Vector2i) -> bool:
					return (
						interaction.in_reach(cell)
						and cell.distance_to(_demolition_site) <= 4
						and placer.can_place_geometry(BuildCosts.WALL_BLOCK, [cell]).is_empty()
					)
			)
			if wall == null:
				_place_error = "no reachable wall site"
				_demolition_stage = "failed"
				return
			_demolition_wall = wall
			requests.place(BuildCosts.WALL_BLOCK, [_demolition_wall])
			_demolition_stage = "wall"
		["wall", "remove wall"]:
			requests.demolish(_demolition_wall)
			_demolition_stage = "wall removed"
		["wall removed", "remove barracks"]:
			requests.demolish(_demolition_site)
			_demolition_stage = "barracks removed"
		["barracks removed", "return"]:
			me.global_position = _demolition_origin
			_demolition_stage = "near"
		["near", "remove tower"]:
			# The owner's refund is the barrier for the preceding foreign request.
			requests.demolish(towers[1])
			requests.demolish(towers[peer])
			_demolition_stage = "done"


func _cell_pair(cell: Vector2i) -> Array[int]:
	return [cell.x, cell.y]


func _demolition_snapshot(main, world) -> Dictionary:
	var watch := option("--demolish-watch")
	if watch.is_empty() or main.world_params == null:
		return {}
	var positions := {}
	for body in world.get_parent().get_children():
		if body is CharacterBody2D and str(body.name).is_valid_int():
			positions[str(body.name)] = [body.global_position.x, body.global_position.y]
	var footprints := {}
	for placement: Dictionary in world.placed_structures().values():
		if placement["name"] not in ["tower_wood", "barracks"]:
			continue
		var anchor: Vector2i = placement["anchor"]
		var cells: Array[Vector2i] = world.structure_placement_at(anchor)["cells"]
		footprints[str(placement["owner"]) + placement["name"]] = cells.map(_cell_pair)
	var checks := {}
	if FileAccess.file_exists(watch):
		var targets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(watch))
		for label in targets:
			var present := 0
			var collision := 0
			for pair in targets[label]:
				var cell := Vector2i(int(pair[0]), int(pair[1]))
				if world.has_wall(cell) or not world.structure_placement_at(cell).is_empty():
					present += 1
				var query := PhysicsPointQueryParameters2D.new()
				query.position = world.to_global(world.map_to_local(cell))
				for hit in world.get_world_2d().direct_space_state.intersect_point(query):
					if hit["collider"] == world:
						collision += 1
						break
			checks[label] = [present, collision]
	return {
		"stage": _demolition_stage,
		"positions": positions,
		"site": _cell_pair(_demolition_site),
		"wall": _cell_pair(_demolition_wall),
		"walls": world.free_wall_cells().map(_cell_pair),
		"footprints": footprints,
		"checks": checks,
	}


func _tower_anchors(world) -> Dictionary:
	var anchors := {}
	for entry in world.placed_structures().values():
		if entry["name"] == "tower_wood":
			anchors[entry["owner"]] = entry["anchor"]
	return anchors


func _scripted_ticks(main, world, text: String) -> void:
	var parts := text.replace(",", " ").strip_edges().split(" ", false)
	if parts.size() < 2:
		return
	var ticks := int(parts[0])
	var delta := float(parts[1])
	var info := _tower_wood(world)
	if info.is_empty():
		return
	for node in main.get_node("World/Mobs").get_children():
		if node is Mob:
			node.global_position = Vector2(100000, 100000)
	if main.multiplayer == null:
		return
	var me: Node2D = main.get_node_or_null("World/" + str(main.multiplayer.get_unique_id()))
	if me == null:
		return
	var centre: Vector2 = world.to_global(world.map_to_local(info["flag"]))
	var capture: TowerCapture = main.get_node("World/TowerCapture")
	me.global_position = centre
	if parts.size() >= 3 and parts[2] == "abandon_first":
		capture.tick(2.0)
		me.global_position = centre + Vector2(64, 0)
		capture.tick(2.0)
		me.global_position = centre
	for _i in ticks:
		capture.tick(delta)


func _wait(ms: int) -> void:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		await process_frame


func _search(world, pred: Callable) -> Variant:
	var spawn: Vector2i = world.resolve_player_spawn()
	for r in range(0, 48):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var cell := spawn + Vector2i(dx, dy)
				if pred.call(cell):
					return cell
	return null


func _tower_ok(world, cell: Vector2i, min_px: float) -> bool:
	var one: Array[Vector2i] = [cell]
	if not ConstructionPlacer.new(world).can_place_geometry(BuildCosts.TOWER, one).is_empty():
		return false
	if min_px <= 0.0:
		return true
	var centre: Vector2 = world.to_global(world.map_to_local(cell))
	for node in world.get_parent().get_children():
		if (
			node is CharacterBody2D
			and str(node.name).is_valid_int()
			and node.global_position.distance_to(centre) < min_px
		):
			return false
		if node is Mob and node.global_position.distance_to(centre) < min_px:
			return false
	for node in world.get_node("../Mobs").get_children():
		if node is Mob and node.global_position.distance_to(centre) < min_px:
			return false
	return true


func _tower_wood(world) -> Dictionary:
	var placed: Dictionary = world.placed_structures()
	var towers: Dictionary = world._structures.towers()
	for id in placed.keys():
		if str(placed[id]["name"]) == "tower_wood" and towers.has(id):
			return {"id": int(id), "flag": towers[id][0], "owner": int(placed[id]["owner"])}
	return {}


func _tower_owner(world) -> int:
	var info := _tower_wood(world)
	return int(info["owner"]) if not info.is_empty() else -1


func _remote_tower(world) -> bool:
	var owner := _tower_owner(world)
	return owner > 1


func _write(main, world, me: Node2D) -> void:
	if probe_out == "":
		return
	var placements := []
	var capture := []
	var points := {}
	if main != null and main.world_params != null:
		var placed: Dictionary = world.placed_structures()
		var ids := placed.keys()
		ids.sort()
		for id in ids:
			var anchor: Vector2i = placed[id]["anchor"]
			placements.append(
				[int(id), placed[id]["name"], int(placed[id]["owner"]), anchor.x, anchor.y]
			)
		for entry in main.get_node("World/TowerCapture").capture_snapshot():
			capture.append([int(entry[0]), int(entry[1]), int(entry[2]), float(entry[3])])
		var scores: Points = main.get_node("Points")
		var score_ids := {1: true}
		var peer := _peer_id(main)
		var uid := int(peer) if peer != "" else 0
		if uid > 0:
			score_ids[uid] = true
		for node in main.get_node("World").get_children():
			if str(node.name).is_valid_int():
				score_ids[int(str(node.name))] = true
		for row in placements:
			score_ids[int(row[2])] = true
		for peer_id in score_ids:
			points[str(peer_id)] = scores.total_of(int(peer_id))
	var inventory: Inventory = main.get_node("Inventory") if main != null else null
	write_result(
		{
			"id": _peer_id(main),
			"ready": main != null and main.world_params != null and me != null,
			"wood": inventory.count_of(Inventory.WOOD) if inventory != null else -1,
			"refused_wood": _refused_wood,
			"stone": inventory.count_of(Inventory.STONE) if inventory != null else -1,
			"demolition": _demolition_snapshot(main, world) if main != null else {},
			"aside": _aside,
			"shot": _shot,
			"recaptured": _recaptured,
			"place_error": _place_error,
			"placements": placements,
			"capture": capture,
			"capture_cues": _capture_cues,
			"points": points,
			"errors": _errors.snapshot(),
		}
	)
