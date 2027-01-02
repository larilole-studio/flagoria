extends "res://tests/helpers/probe_base.gd"

const OBSERVER := "Harvest Observer"
const HARVESTER := "Harvest Player"

var _pose_before_cut := false
var _completed := ""


func _run() -> void:
	var role := option("--role")
	var dedicated := role == "server"
	var main := await open_game(dedicated)
	if main == null:
		quit(1)
		return
	install_round_trip(main)
	if dedicated:
		OS.set_environment("FLAGORIA_SERVER_TRANSPORT", "websocket")
		OS.set_environment("FLAGORIA_WEBSOCKET_BIND", "127.0.0.1")
		var params := MapGenParams.make_defaults()
		params.altitude_seed = 11
		params.moisture_seed = 11
		params.temperature_seed = 11
		params.items_seed = 11
		params.biome_seed = 11
		params.starting_players = 2
		if host_dedicated(main, params) != OK:
			quit(1)
			return
		host_listening()
	else:
		main.get_node("PlayerSessions").key_path_override = probe_out + ".key"
		main.get_node("%JoinName").text = HARVESTER if role == "actor" else OBSERVER
		main.address_entry.text = "ws://127.0.0.1:%d" % probe_port
		await join_game(main)
	var budget := WaitBudget.new(65000)
	var map := main.get_node("World/worldMap") as TileMap
	var interaction := main.get_node("World/Interaction") as Interaction
	var inventory := main.get_node("Inventory") as Inventory
	var dir := probe_out.get_base_dir()
	var targets := {}
	while game_active(main, budget):
		var own := local_player(main)
		if role == "actor" and own != null and targets.is_empty():
			targets = _targets(map, interaction, own.global_position)
		if role != "actor" and targets.is_empty():
			targets = HostListen.read_probe_result(dir.path_join("actor.json")).get("targets", {})
		var actor_id: int = HostListen.read_probe_result(dir.path_join("actor.json")).get("id", 0)
		var command := probe_out + ".harvest"
		var action := (
			FileAccess.get_file_as_string(command) if FileAccess.file_exists(command) else ""
		)
		if (
			role == "actor"
			and not targets.is_empty()
			and not action.is_empty()
			and action != _completed
		):
			var order := ["far", "first", "second", "rock"] if action == "batch" else ["rock"]
			for key in order:
				interaction.request_cut.rpc_id(1, WorldSave.parse_cell(targets[key]))
			if await wait_for_round_trip(main):
				_completed = action
		var harvested := {}
		for key in targets:
			var cell: Vector2i = WorldSave.parse_cell(targets[key])
			harvested[key] = not map.mineable_rock(cell) if key == "rock" else map.has_cut(cell)
		var sprite := main.get_node_or_null("World/%d/ChopSprite" % actor_id) as Sprite2D
		if (
			role == "observer"
			and sprite != null
			and sprite.visible
			and not harvested.get("first", true)
		):
			_pose_before_cut = true
		if snapshot_due(main):
			write_result(
				{
					"id": main.multiplayer.get_unique_id(),
					"peers": peer_positions(main),
					"targets": targets,
					"harvested": harvested,
					"completed": _completed,
					"swinging": sprite != null and sprite.visible,
					"pose_before_cut": _pose_before_cut,
					"wood": inventory.count_of(Inventory.WOOD),
					"stone": inventory.count_of(Inventory.STONE),
				},
				true
			)
		await process_frame
	quit(0)


func _targets(map: TileMap, interaction: Interaction, origin: Vector2) -> Dictionary:
	var center := map.local_to_map(map.to_local(origin))
	var near: Array[Vector2i] = []
	var far := ""
	var rock := ""
	for radius in range(1, 64):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := center + Vector2i(x, y)
				var distance := origin.distance_to(interaction.cell_center(cell))
				var plant := InteractableCatalog.type_at(map.predict_cell(cell)[1])
				if distance < 220.0 and rock.is_empty() and map.mineable_rock(cell):
					rock = WorldSave.cell_key(cell)
				if plant != null:
					if distance < 220.0 and near.size() < 2:
						near.append(cell)
					if distance > 300.0 and far.is_empty():
						far = WorldSave.cell_key(cell)
		if near.size() == 2 and not rock.is_empty() and not far.is_empty():
			return {
				"first": WorldSave.cell_key(near[0]),
				"second": WorldSave.cell_key(near[1]),
				"far": far,
				"rock": rock,
			}
	return {}
