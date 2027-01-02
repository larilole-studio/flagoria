class_name WorldPersistence
extends RefCounted

const RuinedSites := preload("res://Scripts/world/ruined_sites.gd")


static func server_port_from_args(args: PackedStringArray, default_port: int) -> int:
	if not args.has("--server"):
		return 0
	var port_text := str(default_port)
	for i in args.size():
		if args[i] == "--port":
			port_text = args[i + 1] if i + 1 < args.size() else ""
		elif args[i].begins_with("--port="):
			port_text = args[i].trim_prefix("--port=")
	if not port_text.is_valid_int():
		return -1
	var port := port_text.to_int()
	return port if port >= 1 and port <= 65535 else -1


static func load_server_input(args: PackedStringArray) -> Dictionary:
	var save_path := ""
	for arg in args:
		if arg == "--save-file":
			return {"params": null, "error": "use --save-file=<absolute-path>"}
		if arg.begins_with("--save-file="):
			save_path = arg.trim_prefix("--save-file=")
			if not save_path.is_absolute_path() or save_path.get_file().is_empty():
				return {"params": null, "error": "--save-file needs an absolute file path"}
	if not save_path.is_empty():
		if FileAccess.file_exists(save_path) or DirAccess.dir_exists_absolute(save_path):
			return _load_server_save(save_path, save_path, true)
	var path := ""
	for i in args.size():
		if args[i] == "--params":
			path = args[i + 1] if i + 1 < args.size() else ""
			if path == "" or path.begins_with("--"):
				return {"params": null, "error": "--params needs a map save file"}
		elif args[i].begins_with("--params="):
			path = args[i].trim_prefix("--params=")
			if path == "":
				return {"params": null, "error": "--params needs a map save file"}
	if path == "":
		var players := MapGenParams.MAX_STARTING_PLAYERS
		for arg in args:
			if arg.begins_with("--players="):
				var value := arg.trim_prefix("--players=")
				if (
					not value.is_valid_int()
					or value.to_int() not in range(1, MapGenParams.MAX_STARTING_PLAYERS + 1)
				):
					return {
						"params": null,
						"error":
						(
							"--players must be a number from 1 to %d"
							% MapGenParams.MAX_STARTING_PLAYERS
						)
					}
				players = value.to_int()
		var params := MapGen.params.duplicate_params()
		params.starting_players = players
		return {"params": params, "error": "", "fresh_world": true, "save_path": save_path}
	return _load_server_save(path, save_path, save_path.is_empty())


static func _load_server_save(path: String, save_path: String, restore: bool) -> Dictionary:
	var loaded := MapSave.load_world(path)
	var world: WorldSave = loaded["world"]
	return {
		"params": world.params if world != null else null,
		"error": loaded["error"],
		"world": world if restore else null,
		"fresh_world": not restore,
		"save_path": save_path,
	}


static func capture(game: Node, params: MapGenParams, player: Dictionary) -> WorldSave:
	var inputs := params.duplicate_params()
	inputs.day_night_cycle = DayNight.enabled
	var saved := WorldSave.new(inputs)
	var map: TileMap = game.get_node("World/worldMap")
	saved.tuning_overrides = Tuning.overrides_for_save()
	saved.object_changes = map.object_changes()
	saved.tile_edits = BridgeBuilder.to_changes(map.bridges_for_sync())
	saved.structures = StructureSaves.to_changes(map)
	saved.ruined_sites = RuinedSites.for_map(map).snapshot()
	saved.ruin_campaign = game.get_node("World/RuinCampaign").save_state()
	saved.castle_travel = game.get_node("World/CastleTravel").save_state()
	SoldierSaves.capture_world(saved, game)
	saved.player = player.duplicate(true)
	saved.production_stockpiles = game.get_node("World/ProductionUpgrades").capture_stockpiles()
	saved.siege_windows = game.get_node("World/SiegeWindows").save_state()
	game.get_node("PlayerSessions").capture_save(saved)
	saved.clock_elapsed = DayNight.elapsed
	saved.match_seconds = DayNight.match_seconds
	return saved


static func restore_edits(world: TileMap, soldiers: Node, loaded: WorldSave) -> int:
	var bridges: int = world.replace_bridges(BridgeBuilder.from_changes(loaded.tile_edits, world))
	var cuts: int = world.restore_object_changes(loaded.object_changes)
	var structures := StructureSaves.restore(loaded.structures, world)
	var producers := world.get_node_or_null("../ProductionUpgrades") as ProductionUpgrades
	if producers != null:
		producers.restore_stockpiles(loaded.production_stockpiles)
	var sieges := world.get_node_or_null("../SiegeWindows") as SiegeWindows
	if sieges != null:
		sieges.restore(loaded.siege_windows)
	RuinedSites.for_map(world).restore(loaded.ruined_sites)
	var campaign := world.get_node_or_null("../RuinCampaign") as RuinCampaign
	if campaign != null:
		campaign.restore_state(loaded.ruin_campaign)
	var travel := world.get_node_or_null("../CastleTravel")
	if travel != null:
		travel.restore_state(loaded.castle_travel)
	return cuts + bridges + structures + SoldierSaves.restore_world(loaded, soldiers)
