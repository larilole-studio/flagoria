class_name WorldSave
extends RefCounted
## One saved world in memory: the generation inputs plus what was done to the
## world and by the player since it was generated. MapSave reads and writes
## it; docs/world-saves.md describes the file.
##
## Terrain is never stored: the generator rebuilds it from params. The change
## sections are sparse deltas against that generated world, keyed by chunk
## ("cx,cy") and then by cell, so a large world with a few changes stays
## small. They are empty until the features that fill them land.

## Change sections inside "world", in file order.
const WORLD_SECTIONS: Array[String] = ["tile_edits", "object_changes", "structures"]
const RUIN_SITES_VERSION := 1
## Side of a save chunk in cells. Chunk keys in the change sections use this
## fixed grid, not the map's chunk_width and chunk_height (draw sizes that
## the map params can change).
const CHUNK_SIZE := 32

## Generation inputs, seeds resolved.
var params: MapGenParams
## Changed tiles (#41): chunk -> {cell: tile}.
var tile_edits: Dictionary[String, Dictionary] = {}
## Changed world objects (#198): chunk -> {cell: change}.
var object_changes: Dictionary[String, Dictionary] = {}
## Placed structures (#42): chunk -> {cell: structure}.
var structures: Dictionary[String, Dictionary] = {}
## Pending settlement memberships keyed by anchors and cells in the live structures.
var ruined_sites: Array = []
var ruin_campaign: Dictionary = {}
var castle_travel: Dictionary = {}
## The player's own progress (#197). PlayerSave reads it. Empty, or absent
## in an older file, means the default player (spawn, full health, no wood,
## no score, nothing charted).
var player: Dictionary = {}
var host_display_name := ""
var owner_appearances: Dictionary[int, Dictionary] = {}
## Host-owned position and resources keyed by username. Unnamed clients and
## older saves use the client public key fingerprint as the key.
var client_progress: Dictionary = {}
var username_bindings: Dictionary[String, String] = {}
var production_stockpiles: Dictionary[int, Vector2i] = {}
var siege_windows: Dictionary = {}
var island_homes: Array[Vector2i] = []
var admin_profiles: Array[String] = []
var player_invites: Dictionary = {}
## Game version string of the build that last wrote the file. Empty when the
## file was migrated from an older version and has not been saved again.
var game_version: String = ""
## Unix seconds when this file was first written. A migrated older file uses
## the file's modified time, which is the only clock it has.
var created: int = 0
## Unix seconds of the last write.
var updated: int = 0
## Seconds into the day/night cycle (#558). 0, or a missing clock, is the
## start of day. The cycle switch itself is params.day_night_cycle.
var clock_elapsed: float = 0.0
var match_seconds: float = 0.0
## Living trained soldiers (#553). Not a WORLD_SECTIONS chunk dict.
var soldiers: Array = []
## Paid barracks training jobs captured by the host.
var soldier_training: Array = []
var soldier_armour_owners: Array[int] = []
## Gameplay values that differ from the registry defaults (#738).
var tuning_overrides: Dictionary = {}


func _init(inputs: MapGenParams = null) -> void:
	params = inputs


func known_username_bindings() -> Dictionary[String, String]:
	var bindings := username_bindings.duplicate()
	for username in client_progress:
		var legacy: Variant = client_progress[username]
		if bindings.has(username) or not legacy is Dictionary:
			continue
		var fingerprint: Variant = legacy.get("identity")
		if username != fingerprint and _is_username_binding(username, fingerprint):
			bindings[username] = fingerprint.to_lower()
	return bindings


static func _is_username_binding(username: Variant, fingerprint: Variant) -> bool:
	return (
		username is String
		and not username.is_empty()
		and username == username.to_lower()
		and fingerprint is String
		and fingerprint.length() == 64
		and fingerprint.is_valid_hex_number()
		and fingerprint[0] in "0123456789abcdef"
	)


func world_to_dict() -> Dictionary:
	var out := {}
	for section in WORLD_SECTIONS:
		out[section] = get(section)
	if not ruined_sites.is_empty():
		out["ruined_sites"] = {"version": RUIN_SITES_VERSION, "sites": ruined_sites}
	if not ruin_campaign.is_empty():
		out["ruin_campaign"] = ruin_campaign
	if not castle_travel.is_empty():
		out["castle_travel"] = castle_travel
	out["soldiers"] = soldiers
	if not host_display_name.is_empty():
		out["host_display_name"] = host_display_name
	if not owner_appearances.is_empty():
		out["owner_appearances"] = owner_appearances
	if not client_progress.is_empty():
		out["client_progress"] = client_progress
	if not username_bindings.is_empty():
		out["username_bindings"] = username_bindings
	if not production_stockpiles.is_empty():
		var stockpiles := {}
		for owner in production_stockpiles:
			var pending := production_stockpiles[owner]
			stockpiles[str(owner)] = [pending.x, pending.y]
		out["production_stockpiles"] = stockpiles
	if not siege_windows.is_empty():
		out["siege_windows"] = siege_windows
	if not island_homes.is_empty():
		out["island_homes"] = island_homes.map(cell_key)
	if not admin_profiles.is_empty():
		out["admin_profiles"] = admin_profiles
	if not player_invites.is_empty():
		out["player_invites"] = player_invites
	if not soldier_training.is_empty():
		out["soldier_training"] = soldier_training
	if not soldier_armour_owners.is_empty():
		out["soldier_armour_owners"] = soldier_armour_owners
	if not tuning_overrides.is_empty():
		out["tuning"] = tuning_overrides
	return out


func world_from_dict(data: Dictionary) -> String:
	## Fills the change sections from a parsed "world" object; returns "" or
	## an error. A missing section is empty; one of the wrong shape is an error.
	for section in WORLD_SECTIONS:
		var chunks = data.get(section, {})
		if not chunks is Dictionary:
			return "world.%s is not an object" % section
		for chunk in chunks:
			if not chunks[chunk] is Dictionary:
				return "world.%s[%s] is not an object" % [section, chunk]
		(get(section) as Dictionary).assign(chunks)
	ruined_sites = []
	var ruins: Variant = data.get("ruined_sites")
	if ruins is Dictionary and ruins.get("version") == RUIN_SITES_VERSION:
		var sites: Variant = ruins.get("sites")
		if sites is Array:
			ruined_sites = sites.duplicate(true)
	var host_name: Variant = data.get("host_display_name", "")
	host_display_name = host_name if host_name is String else ""
	owner_appearances.clear()
	var appearances: Variant = data.get("owner_appearances")
	if appearances is Dictionary:
		for key in appearances:
			var owner := str(key).to_int()
			if str(owner) != str(key) or owner <= 0 or owner >= (1 << 53):
				continue
			var choice := PlayerAppearance.validated(appearances[key])
			if not choice.is_empty():
				owner_appearances[owner] = choice
	var progress: Variant = data.get("client_progress", {})
	client_progress = progress.duplicate(true) if progress is Dictionary else {}
	var campaign: Variant = data.get("ruin_campaign", {})
	ruin_campaign = campaign.duplicate(true) if campaign is Dictionary else {}
	var travel: Variant = data.get("castle_travel", {})
	castle_travel = travel.duplicate(true) if travel is Dictionary else {}
	var sieges: Variant = data.get("siege_windows")
	siege_windows = sieges.duplicate(true) if sieges is Dictionary else {}
	username_bindings.clear()
	var bindings: Variant = data.get("username_bindings")
	if bindings is Dictionary:
		for username in bindings:
			var fingerprint: Variant = bindings[username]
			if _is_username_binding(username, fingerprint):
				username_bindings[username] = fingerprint.to_lower()
	production_stockpiles.clear()
	var stockpiles: Variant = data.get("production_stockpiles")
	if stockpiles is Dictionary:
		for key in stockpiles:
			var owner := str(key).to_int()
			var pending: Variant = stockpiles[key]
			if (
				str(owner) == str(key)
				and owner > 0
				and owner < (1 << 53)
				and pending is Array
				and pending.size() == 2
				and (pending[0] is int or pending[0] is float)
				and (pending[1] is int or pending[1] is float)
				and is_finite(float(pending[0]))
				and is_finite(float(pending[1]))
			):
				var cap := Tuning.PRODUCTION_STOCKPILE_CAP
				production_stockpiles[owner] = Vector2i(
					clampf(pending[0], 0, cap.x), clampf(pending[1], 0, cap.y)
				)
	island_homes.clear()
	var homes: Variant = data.get("island_homes")
	if homes is Array and homes.size() <= 8:
		for key: Variant in homes:
			var cell: Variant = parse_cell(key) if key is String else null
			if cell == null or cell in island_homes:
				island_homes.clear()
				break
			island_homes.append(cell)
	admin_profiles.clear()
	var admins: Variant = data.get("admin_profiles")
	if admins is Array:
		for profile in admins:
			if profile is String and profile.length() == 64 and profile.is_valid_hex_number():
				admin_profiles.append(profile)
	var invites: Variant = data.get("player_invites")
	player_invites = invites.duplicate(true) if invites is Dictionary else {}
	var troops = data.get("soldiers", [])
	if troops == null:
		troops = []
	if not troops is Array:
		return "world.soldiers is not an array"
	soldiers = troops.duplicate(true)
	var training: Variant = data.get("soldier_training")
	soldier_training = training.duplicate(true) if training is Array else []
	soldier_armour_owners.clear()
	var armoured: Variant = data.get("soldier_armour_owners")
	if armoured is Array:
		for owner in armoured:
			if (
				(owner is int or owner is float)
				and owner >= 1
				and owner < (1 << 53)
				and owner == floorf(owner)
				and int(owner) not in soldier_armour_owners
			):
				soldier_armour_owners.append(int(owner))
	var tuning: Variant = data.get("tuning")
	tuning_overrides = tuning.duplicate() if tuning is Dictionary else {}
	return ""


func clock_to_dict() -> Dictionary:
	return {"elapsed": clock_elapsed, "match_seconds": match_seconds}


func clock_from_variant(data: Variant) -> void:
	## Missing, empty, or a bad elapsed is the start of the cycle.
	clock_elapsed = 0.0
	match_seconds = 0.0
	if not data is Dictionary:
		return
	var raw: Variant = data.get("elapsed", 0)
	if not (raw is int or raw is float):
		return
	var seconds := float(raw)
	if seconds < 0.0 or is_nan(seconds) or is_inf(seconds):
		return
	clock_elapsed = seconds
	var age: Variant = data.get("match_seconds", seconds)
	if (age is float or age is int) and is_finite(float(age)):
		match_seconds = maxf(0.0, float(age))


static func chunk_key(cell: Vector2i) -> String:
	## "cx,cy" of the save chunk that holds `cell` (CHUNK_SIZE cells a side).
	return "%d,%d" % [floori(cell.x / float(CHUNK_SIZE)), floori(cell.y / float(CHUNK_SIZE))]


static func cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


static func parse_cell(key: String) -> Variant:
	## The Vector2i a cell_key names, or null when `key` is not "x,y".
	var parts := key.split(",")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return null
	return Vector2i(parts[0].to_int(), parts[1].to_int())


static func split_changes(changes: Dictionary, per_part: int) -> Array[Dictionary]:
	## `changes` (chunk -> {cell: entry}) cut into parts of at most
	## `per_part` cell entries each, in the same chunk -> cell shape; always
	## at least one part (empty when `changes` is). Used for the join cut list
	## (#354).
	var parts: Array[Dictionary] = [{}]
	var in_part := 0
	for chunk in changes:
		for key in changes[chunk]:
			if in_part == per_part:
				parts.append({})
				in_part = 0
			if not parts[-1].has(chunk):
				parts[-1][chunk] = {}
			parts[-1][chunk][key] = changes[chunk][key]
			in_part += 1
	return parts
