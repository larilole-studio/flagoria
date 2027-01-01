extends "res://tests/helpers/probe_base.gd"
## Dedicated host or joining client for presentation checks.
##   --dedicated starts a headless host with no local player.
##   --load-world=PATH restores a saved world on that host.
##   --profile=PATH keeps a client identity across a restart.
## PATH.walk holds a movement action. PATH.fire throws a bomb. PATH.checkpoint
## asks the host to save. PATH.stop ends the process.

var bomb_phase := ""
var witness := Vector2i.MAX
var _id := 0
var _walking := ""
var _fired := false


func _run() -> void:
	var dedicated := has_option("--dedicated")
	var main = await open_game(dedicated)
	if main == null:
		printerr("dedicated_presentation_probe: needs --port=N and --out=PATH")
		quit(1)
		return
	if dedicated:
		var params: MapGenParams = root.get_node("MapGen").params.duplicate_params()
		params.altitude_seed = 11
		params.moisture_seed = 11
		params.temperature_seed = 11
		params.items_seed = 11
		params.biome_seed = 11
		params.starting_players = 2
		var saved: WorldSave = null
		if has_option("--load-world"):
			saved = MapSave.load_world(option("--load-world"))["world"]
			if saved == null:
				quit(1)
				return
		if main.start_dedicated_server(probe_port, params, saved) != OK:
			quit(1)
			return
		host_listening()
	else:
		if has_option("--profile"):
			main.get_node("PlayerSessions").key_path_override = option("--profile")
		main.get_node("%JoinName").text = option("--name", "Presenter")
		await HostListen.join_when_host_listening(main, probe_port, probe_out)
	_id = main.multiplayer.get_unique_id()
	var budget := WaitBudget.new(90000)
	while game_active(main, budget):
		_service(main)
		if snapshot_due(main):
			write_result(_snapshot(main))
		await process_frame
	finish(main, func() -> void: write_result(_snapshot(main)))


func _service(main: Node) -> void:
	if has_option("--dedicated") and FileAccess.file_exists(probe_out + ".checkpoint"):
		var path := FileAccess.get_file_as_string(probe_out + ".checkpoint")
		var result: Dictionary = main.save_world("", path)
		if not result["error"].is_empty():
			push_error(result["error"])
		DirAccess.remove_absolute(probe_out + ".checkpoint")
	var walk := (
		FileAccess.get_file_as_string(probe_out + ".walk").strip_edges()
		if FileAccess.file_exists(probe_out + ".walk")
		else ""
	)
	if walk != _walking:
		if _walking != "":
			Input.action_release(_walking)
		if walk != "" and InputMap.has_action(walk):
			Input.action_press(walk)
		_walking = walk
	var me := local_player(main) as CharacterBody2D
	if me != null and not _fired and FileAccess.file_exists(probe_out + ".fire"):
		_fired = true
		var wheel := main.get_node("CanvasLayer1/ToolWheel") as ToolWheel
		wheel.select(ToolWheel.Tool.BOMB)
		me.attack_toward("", NAN, Vector2(80, 0))
	var bombs := main.get_node("World/BombThrows") as BombThrows
	for phase in BombThrows.Phase.values():
		if bombs.has_phase(phase):
			bomb_phase = str(phase)
	if me != null and witness == Vector2i.MAX:
		var chart: MapChart = main.get_node("CanvasLayer1/MapChart")
		var map: TileMap = main.get_node("World/worldMap")
		var origin := map.local_to_map(map.to_local(me.global_position))
		if chart.explored.is_explored(origin):
			witness = origin


func _snapshot(main: Node) -> Dictionary:
	var chart: MapChart = main.get_node("CanvasLayer1/MapChart")
	var parchment: ParchmentMap = main.get_node("CanvasLayer1/ParchmentMap")
	var bombs := main.get_node("World/BombThrows") as BombThrows
	var cities := main.get_node("World/Cities") as Cities
	var cell := witness
	if has_option("--fog-witness"):
		var parts := option("--fog-witness").split(",")
		cell = Vector2i(int(parts[0]), int(parts[1]))
	return {
		"id": str(_id),
		"chart_ticking": chart.is_physics_processing(),
		"parchment_updating": parchment.is_processing(),
		"bomb_presentation": bombs.presentation,
		"city_presentation": cities.presentation,
		"bomb_draws": bombs.draws,
		"city_draws": cities.draws,
		"bomb_processing": bombs.is_processing(),
		"city_ticking": cities.is_physics_processing(),
		"explored": chart.explored.explored_count(),
		"witness": [cell.x, cell.y] if cell != Vector2i.MAX else [],
		"witness_charted": cell != Vector2i.MAX and chart.explored.is_explored(cell),
		"cities": cities.cities.size(),
		"bomb_phase": bomb_phase,
		"players": main.multiplayer.get_peers().size() if main.multiplayer.is_server() else 0,
	}
