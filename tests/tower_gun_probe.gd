extends "res://tests/helpers/probe_base.gd"
## One peer of a tower-gun session (#37). Host: --host --save --port --out.
## Client: --port --out --mode=place. Late joiner: --port --out --mode=watch.
## The client places a tower with StructureRequests. The host pins itself
## from a phase file (probe_out + ".phase": "in" or "out"). No timed sleep.

const RAIDER := "tower_test_raider"
const WITNESS := "tower_test_witness"
const SOLDIER := "soldier_1_0"
const LATE_ARROW_START := Vector2(-500, -500)

var _place_error := ""
var _want := Vector2.INF
var _anchor := Vector2i.ZERO
var _chose := false
var _placed := false
var _raid_started := false
var _raid_goal := Vector2i.ZERO
var _raid_tower := -1
var _raider_hp := -1
var _raider_hurt := false
var _raider_dying := false
var _arrow_path: Array = []
var _arrow_cleared := false
var _impact_seen := false
var _arrow_saved := false
var _late_arrow_seen := false
var _late_impact_seen := false
var _preview_range := 0.0
var _captured_ballista: Dictionary = {}
var _upgrade_sent := 0
var _client_tooltip_dismissed := false
var _upgrade_funded := false
var _soldier_staged := false
var _soldier_moving := false
var _soldier_goal := Vector2.ZERO
var _tower_lane := Vector2.ZERO
var _soldier_hurt := false
var _soldier_dying := false


func _run() -> void:
	var save := option("--save")
	var host := has_option("--host")
	var mode := option("--mode", "watch")
	if host and save == "":
		printerr("tower_gun_probe: needs --port, --out, --save with --host, and the main scene")
		quit(1)
		return
	var main = await open_game(host)
	if main == null:
		printerr("tower_gun_probe: needs --port, --out, --save with --host, and the main scene")
		quit(1)
		return
	main.get_node("CanvasLayer2/MainMenu").hide()
	var guns: TowerGuns = main.get_node("World/TowerGuns")
	var late_gate := probe_out.get_base_dir().path_join("p2.json")
	root.get_node("GameSettings").set_tower_range(88.0 if host else 48.0, false)
	if host:
		var error := host_saved_game(main, save)
		if error != "":
			printerr("tower_gun_probe: could not host %s: %s" % [save, error])
			quit(1)
			return
		_park_mobs(main)
		_stop_regen(main)
		# The builder joins beside the defending castle before moving to the
		# test lane. Observe gunfire once a purchased defense is in place.
		guns.set_physics_process(false)
		host_listening()
	else:
		if mode == "watch":
			FileAccess.open(late_gate + ".loaded", FileAccess.WRITE).close()
			if not await wait_for_state(
				func() -> bool: return FileAccess.file_exists(late_gate + ".admit"), 10000
			):
				quit(1)
				return
		await join_game(main)
	var world = main.get_node("World/worldMap")
	var outside_since := 0
	var outside_health := -1
	var held := false
	var dropped_outside := false
	var budget := WaitBudget.new(90000)
	while game_active(main, budget):
		if main.multiplayer == null:
			break
		var me: Node2D = main.get_node_or_null("World/" + str(main.multiplayer.get_unique_id()))
		var ready := main.world_params != null and me != null
		if ready and _preview_range == 0.0:
			var interaction: Interaction = main.get_node("World/Interaction")
			_preview_range = _read_preview(interaction, BuildPlacement.Tool.TOWER)
		if host:
			_gate_late_join(main, guns, late_gate)
			_park_mobs(main)
			_stop_regen(main)
			if has_option("--tower-upgrade") and not _upgrade_funded:
				var ballista := _tower(world, DefenseStats.WOOD)
				if int(ballista.get("owner", 0)) > 1:
					var inventory: Inventory = main.get_node("Inventory")
					inventory.record_peer_credit(ballista["owner"], Vector2i(30, 24))
					_upgrade_funded = true
			var phase := (
				FileAccess.get_file_as_string(probe_out + ".phase").strip_edges()
				if FileAccess.file_exists(probe_out + ".phase")
				else ""
			)
			if phase == "mob_wait" and _raid_tower < 0 and _place_error.is_empty():
				_stage_raider(world, me)
			if phase == "mob_walk" and not _raid_started:
				var raider: Mob = main.get_node_or_null("World/Mobs/" + RAIDER)
				if raider != null:
					raider.assign_raid(_raid_goal, _raid_tower)
					raider.set_physics_process(true)
					_raid_started = true
			if phase == "soldier_wait" and not _soldier_staged and _place_error.is_empty():
				_place_error = _stage_soldier(world, me)
			if phase == "soldier_walk" and not _soldier_moving:
				var soldier := _probe_soldier(main)
				if soldier != null:
					soldier.move_to(_soldier_goal, "regroup")
					soldier.set_physics_process(true)
					_soldier_moving = true
			var info := _tower(world, "tower_wood")
			if not guns.is_physics_processing():
				guns.set_physics_process(not info.is_empty())
			if ready and not info.is_empty() and phase in ["in", "out"]:
				var centre: Vector2 = world.to_global(world.map_to_local(info["flag"]))
				var dir := _away(centre, _other_flags(world, info["flag"]))
				_tower_lane = dir
				var at := centre + dir * (48.0 if phase == "in" else 128.0)
				_pin(me, at)
				var hp := _hp(me)
				if phase == "out":
					var now := Time.get_ticks_msec()
					if outside_since == 0:
						outside_since = now
						outside_health = hp
					elif hp < outside_health:
						dropped_outside = true
					elif (
						not dropped_outside and now - outside_since >= 2000 and hp >= outside_health
					):
						held = true
				else:
					outside_since = 0
					outside_health = -1
					held = false
		elif mode in ["place", "ballista"] and ready and _place_error == "":
			var kind := BuildCosts.TOWER
			var name: String = BuildCosts.NAMED_STRUCTURES[kind]
			if not _castles_seen(world, main.multiplayer.get_unique_id()):
				pass
			elif not _chose:
				var anchor: Variant = _find_anchor(world)
				if anchor is Vector2i:
					_anchor = anchor
					_want = main.get_node("World/Interaction").cell_center(anchor) + Vector2(0, 40)
					_pin(me, _want)
					_chose = true
				else:
					_place_error = "no tower spot far from the castles"
			elif not _placed and FileAccess.file_exists(probe_out + ".go"):
				var one: Array[Vector2i] = [_anchor]
				await fund_fixture(main, Vector2i(24, 0))
				if not main.get_node("World/StructureRequests").place(kind, one):
					_place_error = "place was not sent"
				else:
					_placed = true
			elif (
				_placed
				and int(_tower(world, name).get("owner", -1)) == main.multiplayer.get_unique_id()
			):
				var info := _tower(world, name)
				var centre: Vector2 = world.to_global(world.map_to_local(info["flag"]))
				var dir := _away(centre, _other_flags(world, info["flag"]))
				_pin(me, centre + dir * 200.0)
				if (
					mode == "ballista"
					and _upgrade_sent < 14
					and (_upgrade_sent != 2 or _client_tooltip_dismissed)
				):
					await _try_ballista_upgrade(main, info["id"], info["flag"])
				elif (
					mode == "ballista"
					and not _client_tooltip_dismissed
					and world.structure_placement_at(info["flag"]).get("upgrade_level") == 2
				):
					_client_tooltip_dismissed = await _dismiss_upgraded_ballista(main, info["id"])
					if not _client_tooltip_dismissed:
						_place_error = "The upgraded ballista selection did not clear on touch"
		if snapshot_due(main):
			_write(main, world, me, held, dropped_outside)
		_observe_arrows(guns)
		await process_frame
	finish(main, func() -> void: _write(main, world, local_player(main), held, dropped_outside))


func _park_mobs(main) -> void:
	for node in main.get_node("World/Mobs").get_children():
		if node is Mob and node.name != RAIDER and node.name != WITNESS:
			node.set_physics_process(false)
			node.global_position = Vector2(100000, 100000)


func _read_preview(interaction: Interaction, tool: BuildPlacement.Tool) -> float:
	var before := interaction.mode
	interaction.set_mode(Interaction.Mode.INTERACT)
	interaction.build.set_tool(tool)
	var radius := BuildPreview.firing_range(interaction)
	interaction.build.set_tool(BuildPlacement.Tool.CUT)
	interaction.set_mode(before)
	return radius


func _try_ballista_upgrade(main: Node, id: int, flag: Vector2i) -> void:
	var requested := int(FileAccess.get_file_as_string(probe_out + ".upgrade"))
	if requested != _upgrade_sent + 1:
		return
	var upgrades := main.get_node("World/DefenseUpgrades") as DefenseUpgrades
	if requested == 1:
		var inventory := main.get_node("Inventory") as Inventory
		inventory.add(Inventory.WOOD, 30)
		inventory.add(Inventory.STONE, 24)
		upgrades.upgrade(id, 2)  # A request to skip Lv 2 must be refused.
	elif requested == 2:
		var hud: CanvasLayer = main.get_node("CanvasLayer1")
		hud.show()
		var land: LandScore = main.get_node("World/LandScore")
		land.select_cell(flag)
		var world: TileMap = main.get_node("World/worldMap")
		var at := world.get_global_transform_with_canvas() * world.map_to_local(flag)
		await _tap_at(at)
	elif requested == 3 and not await fund_fixture(main, Vector2i(1020, 816)):
		_place_error = "The later tower upgrades could not be funded"
		return
	upgrades.upgrade(id, requested)
	upgrades.upgrade(id, requested)
	_upgrade_sent = requested


func _dismiss_upgraded_ballista(main: Node, id: int) -> bool:
	var land: LandScore = main.get_node("World/LandScore")
	var popup: WorldTooltip = main.get_node("CanvasLayer1/TowerUpgrade")
	if land.selected_tower != id:
		printerr("ballista dismissal: expected selection %d, got %d" % [id, land.selected_tower])
		return false
	if not await wait_for_state(popup.is_visible_in_tree, 1000):
		printerr("ballista dismissal: Ballista popup did not show")
		return false
	var viewport := root.get_visible_rect()
	var point := viewport.get_center()
	# Use the end of the viewport opposite the anchored card.
	point.x = viewport.end.x - 1.0 if popup.position.x < point.x else viewport.position.x + 1.0
	await _tap_at(point)
	return await wait_for_state(
		func() -> bool: return land.selected_tower == -1 and not popup.is_visible_in_tree(), 1000
	)


func _tap_at(point: Vector2) -> void:
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.pressed = pressed
		touch.position = root.get_final_transform() * point
		Input.parse_input_event(touch)
		Input.flush_buffered_events()
		await process_frame


func _stage_raider(world: TileMap, me: Node2D) -> void:
	var anchor: Variant = _find_anchor(world)
	if not anchor is Vector2i:
		_place_error = "no host tower spot with a raid corridor"
		return
	var flag: Vector2i = anchor + Vector2i.UP
	var centre := world.to_global(world.map_to_local(flag))
	var dir := _away(centre, _other_flags(world, flag))
	var start := centre + dir * 96.0
	world.generate_chunk(world.map_to_local(anchor))
	world.generate_chunk(world.to_local(start))
	var one: Array[Vector2i] = [anchor]
	_pin(me, world.to_global(world.map_to_local(anchor)) + Vector2(0, 40))
	current_scene.get_node("Inventory").add(Inventory.WOOD, 24)
	if not world.get_node("../StructureRequests").place(BuildCosts.TOWER, one):
		_place_error = "host tower request rejected"
		return
	var tower := _tower(world, "tower_wood", 1)
	if tower.is_empty():
		_place_error = "host tower missing after placement"
		return
	_raid_tower = tower["id"]
	_raid_goal = flag + Vector2i(dir) * 3
	_pin(me, centre + dir.orthogonal() * 112.0)
	var mobs: MobSpawner = world.get_node("../Mobs")
	mobs.set_physics_process(false)
	# This probe assigns the raid itself after the client sees the spawn.
	# Stop the ambient director from clearing that assignment.
	world.get_node("../RaidDirector").set_physics_process(false)
	_spawn_mob(mobs, RAIDER, start)
	_spawn_mob(mobs, WITNESS, centre + dir * 128.0)


func _spawn_mob(mobs: MobSpawner, name: String, at: Vector2) -> void:
	var mob: Mob = mobs.spawner.spawn(
		{"name": name, "type": MobCatalog.SLIME, "pos": mobs.to_local(at), "seed": 11}
	)
	mob.set_physics_process(false)


func _stage_soldier(world: TileMap, me: Node2D) -> String:
	# Build a host barracks, then use the regular training and spawn path.
	var placer := ConstructionPlacer.new(world)
	var anchor := Vector2i.MAX
	var origin: Vector2i = world.resolve_player_spawn()
	for x in range(-15, 16):
		for y in range(-15, 16):
			var site := origin + Vector2i(x, y)
			if placer.can_place_geometry(BuildCosts.BARRACKS, [site]).is_empty():
				anchor = site
				break
		if anchor != Vector2i.MAX:
			break
	if anchor == Vector2i.MAX:
		return "no barracks site"
	var centre := world.to_global(world.map_to_local(anchor))
	world.generate_chunk(world.to_local(centre))
	var parked := me.global_position
	_pin(me, centre + Vector2(0, 48))
	var inventory: Inventory = current_scene.get_node("Inventory")
	inventory.add(Inventory.WOOD, 52)
	inventory.add(Inventory.STONE, 34)
	var structures := world.get_node("../StructureRequests") as StructureRequests
	if not structures.place(BuildCosts.BARRACKS, [anchor]):
		return (
			"host barracks placement refused: %s"
			% [placer.can_place_geometry(BuildCosts.BARRACKS, [anchor])]
		)
	var soldiers: SoldierRequests = world.get_node("../Soldiers")
	_pin(me, centre + Vector2(0, 24))
	soldiers.train(anchor)
	soldiers.advance(Tuning.value(&"soldiers.train_seconds"))
	_pin(me, parked)
	var soldier := _probe_soldier(current_scene)
	if soldier == null:
		return "host soldier did not train"
	var enemy_tower := _tower(world, "tower_wood")
	var flag: Vector2i = enemy_tower["flag"]
	var tower_centre := world.to_global(world.map_to_local(flag))
	var start := tower_centre + _tower_lane * 96.0
	_pin(me, tower_centre + _tower_lane * 128.0)
	world.generate_chunk(world.to_local(start))
	soldier.set_physics_process(false)
	soldier.global_position = start
	_soldier_goal = tower_centre + _tower_lane * 64.0
	_soldier_staged = true
	return ""


func _probe_soldier(main: Node) -> Soldier:
	return main.get_node_or_null("World/Soldiers/" + SOLDIER) as Soldier


func _stop_regen(main) -> void:
	## Regen restores one half-heart every 5 s from the moment a player
	## spawns. The late joiner starts only after the hit and the outside
	## hold, and a loaded runner can take longer than the rest of that
	## window to reach ready. Both peers then report full health and the
	## check cannot tell a synced hit from a miss. heal() runs on the
	## server only, so stopping these timers keeps the damaged value.
	var world: Node = main.get_node_or_null("World")
	if world == null:
		return
	for node in world.get_children():
		if node is CharacterBody2D:
			var timer := node.get_node_or_null("regen_timer") as Timer
			if timer:
				timer.stop()


func _pin(body: Node2D, at: Vector2) -> void:
	body.set_physics_process(false)
	var shape := body.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape:
		shape.disabled = true
	body.global_position = at


func _hp(body: Node) -> int:
	var health := body.get_node_or_null("Health") as PlayerHealth
	return health.health if health != null else -1


func _peer_id(main) -> String:
	if main == null or main.multiplayer == null:
		return ""
	return str(main.multiplayer.get_unique_id())


func _tower(world, kind: String, wanted_owner := 0) -> Dictionary:
	var placed: Dictionary = world.placed_structures()
	var towers: Dictionary = world._structures.towers()
	for id in placed.keys():
		var owner := int(placed[id]["owner"])
		if (
			placed[id]["name"] == kind
			and towers.has(id)
			and (wanted_owner == 0 or wanted_owner == owner)
		):
			return {"id": int(id), "flag": towers[id][0], "owner": owner}
	return {}


func _other_flags(world, except: Vector2i) -> Array:
	var out: Array = []
	var towers: Dictionary = world._structures.towers()
	for id in towers:
		for cell in towers[id]:
			if cell != except:
				out.append(world.to_global(world.map_to_local(cell)))
	return out


func _away(centre: Vector2, others: Array) -> Vector2:
	var dir := Vector2.RIGHT
	var nearest := INF
	var from := Vector2.ZERO
	for other in others:
		var d: float = centre.distance_to(other)
		if d < nearest:
			nearest = d
			from = other
	if nearest < INF / 2.0:
		var delta := centre - from
		if absf(delta.x) >= absf(delta.y):
			dir = Vector2.RIGHT if delta.x >= 0.0 else Vector2.LEFT
		else:
			dir = Vector2.DOWN if delta.y >= 0.0 else Vector2.UP
	return dir


func _castles_seen(world, my_id: int) -> bool:
	var host := false
	var mine := false
	for entry in world.placed_structures().values():
		if str(entry["name"]) != "castle":
			continue
		if int(entry["owner"]) == 1:
			host = true
		if int(entry["owner"]) == my_id:
			mine = true
	return host and mine


func _find_anchor(world) -> Variant:
	var spawn: Vector2i = world.resolve_player_spawn()
	for r in range(12, 90):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var anchor := spawn + Vector2i(dx, dy)
				var one: Array[Vector2i] = [anchor]
				if not (
					ConstructionPlacer
					. new(world)
					. can_place_geometry(BuildCosts.TOWER, one)
					. is_empty()
				):
					continue
				var stance: Vector2 = world.to_global(world.map_to_local(anchor)) + Vector2(0, 40)
				if not WorldCellQueries.position_on_land(world, stance):
					continue
				var flag := anchor + Vector2i(0, -1)
				var centre: Vector2 = world.to_global(world.map_to_local(flag))
				var others := _other_flags(world, flag)
				var dir := _away(centre, others)
				if (
					_corridor(world, flag, dir)
					and _clear_of(centre + dir * 48.0, others, 96.0)
					and _clear_of(centre + dir * 128.0, others, 96.0)
					and _clear_of(centre, others, 96.0)
				):
					return anchor
	return null


func _corridor(world, flag: Vector2i, dir: Vector2) -> bool:
	## Clear land just outside the ring, along `dir`, including the stand at 8 cells.
	var step := Vector2i(int(dir.x), int(dir.y))
	for i in range(2, 9):
		var cell := flag + step * i
		if not world.predicted_clear(cell):
			return false
		if world.has_wall(cell) or world._structures.has_cell(cell):
			return false
	return true


func _clear_of(at: Vector2, others: Array, gap: float) -> bool:
	for other in others:
		if at.distance_to(other) < gap:
			return false
	return true


func _observe_arrows(guns: TowerGuns) -> void:
	if guns.arrows.is_empty():
		_arrow_cleared = _arrow_cleared or not _arrow_path.is_empty()
		return
	var arrow := guns.arrows[0]
	for active in guns.arrows:
		if active.from == LATE_ARROW_START:
			_late_arrow_seen = _late_arrow_seen or active.in_flight()
			_late_impact_seen = _late_impact_seen or not active.in_flight()
		else:
			_impact_seen = _impact_seen or not active.in_flight()
	if _arrow_path.is_empty():
		_arrow_path = [str(arrow.from), str(arrow.to)]
	var shot := option("--arrow-shot")
	if not _arrow_saved and not shot.is_empty() and arrow.in_flight() and arrow.elapsed >= 0.12:
		var image := guns.get_viewport().get_texture().get_image()
		if image != null:
			_arrow_saved = image.save_png(shot) == OK
	var soldier_shot := option("--soldier-shot")
	var soldier := _probe_soldier(current_scene)
	if (
		not soldier_shot.is_empty()
		and not FileAccess.file_exists(soldier_shot)
		and soldier != null
		and soldier.sprite.visible
		and arrow.in_flight()
		and arrow.to.distance_to(soldier.global_position) < 8.0
		and arrow.elapsed >= 0.06
	):
		var image := guns.get_viewport().get_texture().get_image()
		if image != null:
			image.save_png(soldier_shot)


func _gate_late_join(main: Node, guns: TowerGuns, gate: String) -> void:
	if not FileAccess.file_exists(gate + ".loaded"):
		return
	if not FileAccess.file_exists(gate + ".admit"):
		# Hold a partially traveled bolt so the late peer must get its live state.
		guns.set_physics_process(false)
		var goal := LATE_ARROW_START + Vector2(160, 0)
		var at := LATE_ARROW_START + Vector2(30, 0)
		guns.show_arrow(-1, LATE_ARROW_START, goal, NodePath(), at, Vector2.RIGHT, 0.2)
		guns.show_arrow.rpc(-1, LATE_ARROW_START, goal, NodePath(), at, Vector2.RIGHT, 0.2)
		FileAccess.open(gate + ".admit", FileAccess.WRITE).close()
	elif main.multiplayer.get_peers().size() >= 2:
		guns.set_physics_process(true)


func _write(main, world, me: Node2D, held: bool, dropped_outside: bool) -> void:
	if probe_out == "":
		return
	var players := {}
	var host_health := -1
	var raider_position := Vector2.INF
	var soldier_hp := -1
	if main != null:
		var soldier := _probe_soldier(main)
		if soldier != null:
			soldier_hp = soldier.hp
			_soldier_hurt = _soldier_hurt or soldier_hp == 5
			_soldier_dying = _soldier_dying or soldier_hp == 0
		var raider: Mob = main.get_node_or_null("World/Mobs/" + RAIDER)
		if raider != null:
			raider_position = raider.global_position
		_raider_hp = raider.hp if raider != null else -1
		_raider_hurt = _raider_hurt or _raider_hp == 1
		_raider_dying = _raider_dying or _raider_hp == 0
		var host: Node = main.get_node_or_null("World/1")
		if host != null:
			host_health = _hp(host)
		for node in main.get_node("World").get_children():
			if node is CharacterBody2D and str(node.name).is_valid_int():
				players[str(node.name)] = [node.global_position.x, node.global_position.y]
	var info := _tower(world, "tower_wood") if world != null else {}
	var ballista := info
	var level := 0
	var ballista_hp := 0
	var upgrade_range := 0.0
	var ballista_look := false
	if me != null and not ballista.is_empty():
		_capture_ballista("--ballista-shot")
		var placement: Dictionary = world.structure_placement_at(ballista["flag"])
		level = placement.get("upgrade_level", 0)
		ballista_hp = main.get_node("World/BuildingHealth").hp(ballista["id"])
		upgrade_range = main.get_node("World/TowerGuns").firing_range(DefenseStats.WOOD, level)
		var marker := world.find_child("LevelMarker", true, false) as Label
		if marker != null:
			ballista_look = marker.get_parent().self_modulate == Color(0.64, 0.83, 1.0)
		if level == 2:
			_capture_ballista("--upgrade-shot")
	write_result(
		{
			"id": _peer_id(main),
			"ready": main != null and main.world_params != null and me != null,
			"self_health": _hp(me) if me != null else -1,
			"host_health": host_health,
			"want": [_want.x, _want.y] if _want != Vector2.INF else [],
			"anchor": [_anchor.x, _anchor.y] if _chose else [],
			"placed": _placed,
			"tower_owner": int(info["owner"]) if not info.is_empty() else -1,
			"held": held,
			"dropped_outside": dropped_outside,
			"players": players,
			"raider_hp": _raider_hp,
			"raider_position": str(raider_position),
			"raid_goal": str(_raid_goal),
			"raider_hurt": _raider_hurt,
			"raider_dying": _raider_dying,
			"witness": main != null and main.has_node("World/Mobs/" + WITNESS),
			"arrow_path": _arrow_path,
			"arrow_cleared": _arrow_cleared,
			"impact_seen": _impact_seen,
			"late_arrow_seen": _late_arrow_seen,
			"late_impact_seen": _late_impact_seen,
			"preview_range": _preview_range,
			"ballista_owner": int(ballista.get("owner", -1)),
			"ballista_upgrade": level,
			"client_tooltip_dismissed": _client_tooltip_dismissed,
			"ballista_hp": ballista_hp,
			"ballista_range": upgrade_range,
			"ballista_look": ballista_look,
			"stone": main.get_node("Inventory").count_of(Inventory.STONE) if main != null else -1,
			"wood": main.get_node("Inventory").count_of(Inventory.WOOD) if main != null else -1,
			"soldier_hp": soldier_hp,
			"soldier_hurt": _soldier_hurt,
			"soldier_dying": _soldier_dying,
			"place_error": _place_error,
			"errors": _errors.snapshot(),
		}
	)


func _capture_ballista(key: String) -> void:
	var path := option(key)
	if _captured_ballista.has(key) or path.is_empty() or DisplayServer.get_name() == "headless":
		return
	_captured_ballista[key] = true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
