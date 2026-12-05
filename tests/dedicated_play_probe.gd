extends "res://tests/helpers/probe_base.gd"
## The CLI dedicated server and both clients publish their view after each round action.

const Digest := preload("res://tests/helpers/late_join_digest.gd")
const SHORE := Vector2i(5, -8)
const BRIDGE: Array[Vector2i] = [Vector2i(3, -8), Vector2i(4, -8)]
const WAIT_MS := 6000

var _main: Node
var _world: TileMap
var _interaction: Interaction
var _requests: StructureRequests
var _inventory: Inventory
var _dedicated := false
var _step := ""
var _error := ""
var _plant: Vector2i
var _mob_name: String
var _mob_states: Array[int] = []
var _next_swing := 0
var _sites := {}


func _run() -> void:
	_dedicated = has_option("--server")
	_mob_name = option("--mob")
	var cell: Variant = WorldSave.parse_cell(option("--plant"))
	if cell == null:
		quit(1)
		return
	_plant = cell
	if _dedicated:
		root.get_node("GameSettings").set_mob_rate(option("--rate").to_float(), false)
	_main = await open_game(_dedicated)
	if _main == null:
		quit(1)
		return
	_world = _main.get_node("World/worldMap")
	_interaction = _main.get_node("World/Interaction")
	_requests = _main.get_node("World/StructureRequests")
	_inventory = _main.get_node("Inventory")
	install_round_trip(_main)
	if _dedicated:
		if _main.world_params == null or not _main.multiplayer.is_server():
			quit(1)
			return
		host_listening()
	else:
		_main.get_node("PlayerSessions").key_path_override = option("--profile", probe_out + ".key")
		await join_game(_main)
	var budget := WaitBudget.new(90000)
	while game_active(_main, budget):
		var player := local_player(_main)
		var mob := _main.get_node_or_null("World/Mobs/" + _mob_name) as Mob
		_watch_mob(mob, player)
		var path := probe_out + ".round"
		if FileAccess.file_exists(path):
			var command := FileAccess.get_file_as_string(path).strip_edges()
			if not command.is_empty() and command != _step:
				await _play_step(command, player)
		if snapshot_due(_main):
			_publish(player)
		await process_frame
	finish(_main, func() -> void: _publish(local_player(_main)))


func _play_step(command: String, player: Node2D) -> void:
	_step = command
	if _dedicated:
		_server_step(command)
		return
	if (player == null or not await _client_step(command, player)) and _error.is_empty():
		_error = command


func _server_step(command: String) -> void:
	var parts := command.split(":", true, 1)
	match parts[0]:
		"fund":
			var peer := int(parts[1])
			if peer not in _main.multiplayer.get_peers():
				_error = "fixture recipient is missing"
				return
			var mobs := _main.get_node("World/Mobs") as MobSpawner
			mobs.clear_mobs()
			mobs.set_physics_process(false)
			_main.get_node("World/TowerGuns").set_physics_process(false)
			Inventory.issue_yields(
				_interaction, peer, _plant, {Inventory.WOOD: 250, Inventory.STONE: 250}
			)
		"produce":
			_world.mine_production.advance(60.0)
		_:
			_error = command


func _client_step(command: String, player: Node2D) -> bool:
	var accepted := false
	match command:
		"cut":
			var at := _interaction.cell_center(_plant) + Vector2(12, 0)
			accepted = await _stand(player, at)
			if accepted:
				_interaction._cut(_plant)
		"hit":
			accepted = true  # _watch_mob swings until the watched mob despawns.
		"build":
			accepted = await _build_camp(player)
		"bridge":
			accepted = (
				await _stand(player, _interaction.cell_center(SHORE))
				and _interaction.place_planks(BRIDGE)
			)
		"train":
			var barracks: Vector2i = _sites[BuildCosts.BARRACKS]
			accepted = await _stand(player, SoldierRequests.spawn_cell(_world, barracks, 0))
			if accepted:
				var soldiers := _main.get_node("World/Soldiers") as SoldierRequests
				soldiers.train(barracks)
		"hold":
			var soldiers := _main.get_node("World/Soldiers") as SoldierRequests
			soldiers.choose_order("hold")
			accepted = true
		"retreat", "home":
			accepted = await _stand(player, _interaction.cell_center(SHORE))
		"capture":
			var tower := _tower_anchor()
			accepted = tower != Vector2i.MAX and await _stand(player, _capture_site(tower))
		"demolish":
			var wall: Vector2i = _sites[BuildCosts.WALL_BLOCK]
			accepted = await _stand(player, _standing_site(wall)) and _requests.demolish(wall)
		"leave":
			_main.quit_game()
			accepted = true
	return accepted


func _build_camp(player: Node2D) -> bool:
	for kind in [BuildCosts.TOWER, BuildCosts.MINE, BuildCosts.WALL_BLOCK, BuildCosts.BARRACKS]:
		if not await _place_near_spawn(player, kind):
			return false
	return true


func _place_near_spawn(player: Node2D, kind: StringName) -> bool:
	var placer := ConstructionPlacer.new(_world)
	var spawn: Vector2i = _world.resolve_player_spawn()
	var attempts := 0
	for ring in range(4, 30):
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring:
					continue
				var cell := spawn + Vector2i(x, y)
				var cells: Array[Vector2i] = [cell]
				if not placer.can_place_geometry(kind, cells).is_empty():
					continue
				if (
					kind == BuildCosts.BARRACKS
					and not SoldierRequests.spawn_cell(_world, cell, 0).is_finite()
				):
					continue
				if kind == BuildCosts.TOWER and not _capture_site(cell).is_finite():
					continue
				var at := _standing_site(cell, 4)
				if not at.is_finite():
					continue
				if not await _stand(player, at):
					_error = "%s at %s: host did not see the build position" % [kind, cell]
					return false
				if not placer.can_place_geometry(kind, cells).is_empty():
					continue
				if not _requests.place(kind, cells) or not await wait_for_round_trip(_main):
					_error = "%s at %s: no build round trip" % [kind, cell]
					return false
				if _placement_visible(kind, cell):
					_sites[kind] = cell
					return true
				attempts += 1
				if attempts >= 8:
					_error = "%s: no site accepted through the host request" % kind
					return false
	_error = "%s: no site near the spawn" % kind
	return false


func _placement_visible(kind: StringName, cell: Vector2i) -> bool:
	if kind == BuildCosts.WALL_BLOCK:
		return _world.has_wall(cell)
	return _world.structure_placement_at(cell).get("name") == BuildCosts.NAMED_STRUCTURES[kind]


func _standing_site(cell: Vector2i, steps := 3) -> Vector2:
	for direction in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT]:
		var target: Vector2i = cell + direction * steps
		if _world.predicted_clear(target):
			return _interaction.cell_center(target)
	return Vector2.INF


func _capture_site(anchor: Vector2i) -> Vector2:
	var flag := anchor + Vector2i.UP
	var at := _standing_site(flag, 2)
	if not at.is_finite():
		return at
	return at.move_toward(_interaction.cell_center(flag), 2.0)


func _tower_anchor() -> Vector2i:
	for entry: Dictionary in _world.placed_structures().values():
		if entry["name"] == BuildCosts.NAMED_STRUCTURES[BuildCosts.TOWER]:
			return entry["anchor"]
	return Vector2i.MAX


func _stand(player: Node2D, at: Vector2) -> bool:
	if not at.is_finite():
		return false
	player.global_position = at
	player.velocity = Vector2.ZERO
	var cell := _world.local_to_map(_world.to_local(at))
	return await wait_for_state(
		func() -> bool:
			var settled := player.global_position
			return (
				_world.local_to_map(_world.to_local(settled)) == cell
				and host_sees_position(str(player.name), settled)
			),
		WAIT_MS
	)


func _watch_mob(mob: Mob, player: Node2D) -> void:
	if mob == null:
		return
	if mob.state not in _mob_states:
		_mob_states.append(mob.state)
	if _step != "hit" or player == null:
		return
	var blade := player.get_node("weapon/sword/CollisionShape2D") as Node2D
	player.position += mob.hurt_box.global_position - blade.global_position
	player.velocity = Vector2.ZERO
	if Time.get_ticks_msec() >= _next_swing and not player.isAttacking:
		player.attack_animation.rpc()
		_next_swing = Time.get_ticks_msec() + 600


func _publish(player: Node2D) -> void:
	var ready := _main.world_params != null and (_dedicated or player != null)
	var balances := {}
	var digest := {}
	if ready:
		digest = _shared_digest(_main.has_node("World/Mobs/" + _mob_name))
		if _dedicated:
			for peer in _main.multiplayer.get_peers():
				var balance := _inventory.peer_balance(peer)
				balances[str(peer)] = [balance.x, balance.y]
	var at: Array = [player.position.x, player.position.y] if player != null else []
	write_result(
		{
			"id": str(_main.multiplayer.get_unique_id()),
			"ready": ready,
			"step": _step,
			"error": _error,
			"peers": peer_positions(_main),
			"position": at,
			"balance": [_inventory.count_of(Inventory.WOOD), _inventory.count_of(Inventory.STONE)],
			"host_balances": balances,
			"digest": digest,
			"plant_visible": _world.get_cell_source_id(1, _plant) >= 0,
			"stump_visible":
			(
				_world.get_cell_source_id(1, _plant) < 0
				and _world.get_cell_source_id(_world.GROUND_DECOR_LAYER, _plant) >= 0
			),
			"mob_states": _mob_states,
		},
		true
	)


func _shared_digest(mob_present: bool) -> Dictionary:
	var rows := Digest.capture(_main, root.get_node("DayNight"))
	var cuts: Array = []
	for chunk: Dictionary in rows["cuts"].values():
		cuts.append_array(chunk.keys())
	cuts.sort()
	return {
		"cuts": cuts,
		"mob_present": mob_present,
		"buildings": rows["buildings"],
		"production": rows["production"],
		"planks": rows["planks"],
		"soldiers": rows["soldiers"],
		"towers": rows["towers"],
		"walls": rows["walls"].filter(func(row: Array) -> bool: return row.size() in [4, 5]),
	}
