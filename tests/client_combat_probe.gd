extends "res://tests/helpers/probe_base.gd"
## Listen host and client publish the same combat observations from real ENet peers.
## Commands arrange a known encounter; the sword, mob attacks and respawn run in game.

const HOST_MARK := Vector2(8, 8)
const CLIENT_MARK := Vector2(168, 8)
const MOB_NEAR := CLIENT_MARK + Vector2(19, 12)
const MOB_NAME := "combat_slime"
const AIM := PI / 6.0

var damage_health: Array[int] = []
var spawn_at := []
var swing_count := 0
var swinging := false
var aim := []
var phase := ""


func _run() -> void:
	var host := has_option("--host")
	var main := await open_game(host)
	if main == null:
		quit(1)
		return
	var mobs := main.get_node("World/Mobs") as MobSpawner
	if host:
		if not host_saved_game(main, option("--save")).is_empty():
			quit(1)
			return
		mobs.clear_mobs()
		mobs.set_physics_process(false)
		main.get_node("World/TowerGuns").set_physics_process(false)
		var map: TileMap = main.get_node("World/worldMap")
		if not [HOST_MARK, CLIENT_MARK, MOB_NEAR].all(
			func(at: Vector2) -> bool: return WorldCellQueries.valid_position(map, at)
		):
			printerr("client combat probe: encounter is off land")
			quit(1)
			return
		clear_sword_lane(map)
		local_player(main).position = HOST_MARK
		var spawned := mobs.spawn_unit(
			{
				"name": MOB_NAME,
				"type": MobCatalog.SLIME,
				"pos": CLIENT_MARK + Vector2(120, 70),
				"seed": 11
			}
		)
		if spawned == null:
			printerr("client combat probe: slime spawn is off land")
			quit(1)
			return
		host_listening()
	else:
		await join_game(main)

	var client: Node2D = null
	var health: PlayerHealth = null
	var inventory := main.get_node("Inventory") as Inventory
	inventory.add(Inventory.WOOD, 3 if host else 7)
	inventory.add(Inventory.STONE, 2 if host else 5)
	var deadline := Time.get_ticks_msec() + 45000
	while game_active(main, deadline):
		var mob := mobs.get_node_or_null(MOB_NAME) as Mob
		if client == null:
			client = find_client(main)
			if client != null:
				health = client.get_node("Health")
				health.damaged.connect(
					func(_amount: int) -> void: damage_health.append(health.health)
				)
				health.respawned.connect(func(at: Vector2) -> void: spawn_at.assign([at.x, at.y]))
				if not host:
					client.set_physics_process(false)
					health.respawned.connect(
						func(_at: Vector2) -> void: client.set_physics_process(true)
					)
				client.get_node("regen_timer").stop()
		if client != null:
			# The initial host spawn position can arrive after the player node.
			if not host and health.respawn_count == 0:
				client.position = CLIENT_MARK
			var active: bool = client.isAttacking
			if active and not swinging:
				swing_count += 1
				aim = [client.lastAnimDirection, client.swing_turn]
			swinging = active
			if mob != null and health.is_dead() and host:
				mob.queue_free()
			elif mob != null:
				handle_command(host, client)
				if phase == "near":
					mob.position = MOB_NEAR
				elif phase == "contact":
					mob.position = client.position
		if snapshot_due(main):
			write_state(main, client, health, mob, inventory)
		await process_frame
	finish(main, write_state.bind(main, client, health, mobs.get_node_or_null(MOB_NAME), inventory))


func clear_sword_lane(map: TileMap) -> void:
	# A planted tree or castle wall would turn the range check into a LOS check.
	var stand := map.local_to_map(CLIENT_MARK)
	for x in range(stand.x - 1, stand.x + 3):
		for y in range(stand.y - 1, stand.y + 3):
			map.claim_ground(Vector2i(x, y), TileCatalog.GRASS_A)
			map.erase_cell(1, Vector2i(x, y))


func find_client(main: Node) -> Node2D:
	if not main.multiplayer.is_server():
		return local_player(main)
	for id in main.multiplayer.get_peers():
		return main.get_node_or_null("World/" + str(id))
	return null


func handle_command(host: bool, client: Node2D) -> void:
	var path := probe_out + ".combat"
	if not FileAccess.file_exists(path):
		return
	var command := FileAccess.get_file_as_string(path)
	if command == phase:
		return
	phase = command
	match command:
		"swing_far", "swing_near":
			if not host:
				client.attack_toward("Right", AIM)


func write_state(
	main, client: Node2D, health: PlayerHealth, mob: Mob, inventory: Inventory
) -> void:
	write_result(
		{
			"phase": phase,
			"peers": peer_positions(main),
			"client": str(client.name) if client != null else "",
			"health": health.health if health != null else -1,
			"damage_health": damage_health,
			"respawns": health.respawn_count if health != null else -1,
			"owner_respawns": client.owner_respawns if client != null else -1,
			"spawn_at": spawn_at,
			"mob": [mob.hp, mob.state] if mob != null else [],
			"mob_near": mob != null and mob.position.distance_to(CLIENT_MARK) < 25.0,
			"swing_count": swing_count,
			"swinging": swinging,
			"aim": aim,
			"inventory": [inventory.count_of(Inventory.WOOD), inventory.count_of(Inventory.STONE)],
		},
		true
	)
