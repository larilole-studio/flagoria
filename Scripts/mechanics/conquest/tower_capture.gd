class_name TowerCapture
extends Node2D
## Flag towers change hands (#274): a placement's `team` flag is its tower.
## Living players (side = peer id) and mobs that are not dying (side
## StructurePlacer.OWNER_MOBS) inside CAPTURE_RADIUS of the flag cell's
## centre take part. Every tick, per tower:
## - the owner's side inside: progress pauses (a defender holds it);
## - two or more other sides inside: contested, progress freezes;
## - one other side inside: its progress grows; a side that is not the one
##   holding progress first drains the old progress to 0, then starts its own;
## - nobody inside: progress drains at the same rate.
## Progress reaching CAPTURE_TIME hands the tower to that side
## (StructurePlacer.set_owner: owner entry and flag colour only).
## Mobs have no seeking yet (#280); they count when they wander or chase in.
## In multiplayer only the host advances progress (#497). Clients apply
## receive_capture_state. A late joiner gets capture_snapshot from the host.
## Lives under World next to worldMap, Mobs and the players; draws the bars.
## The tower list is cached and refreshed on worldMap.ground_changed so a
## tick does not deep-copy placements()/towers(); players are gathered once
## per tick instead of scanning World children per tower (#378).

enum SiegeEncounter { PROTECTED_PERIMETER = 1, OWN_HOME_UNDER_SIEGE = 2 }

const CAPTURE_TIME := 5.0  ## s for one side alone to take a tower
const CAPTURE_RADIUS := 32.0  ## px (2 cells) from the flag cell's centre
const CAPTURE_CUE := preload("res://art/audio/sfx/world/tower_capture_01.wav")
const StructureArt := preload("res://Scripts/mechanics/structures/structure_art.gd")
const RuinedSites := preload("res://Scripts/world/ruined_sites.gd")
const BAR_SIZE := Vector2(16, 3)  ## px, drawn above the flag cell
const BAR_OFFSET := Vector2(-8, -14)  ## px from the flag cell's centre
const BAR_BACK := Color(0.08, 0.07, 0.12, 0.85)
const FLAG_ATLAS := preload("res://art/flagoria/flagoria_tiles_v4.png")
const ROOF_FLAG_OFFSET := Vector2(0, -StructureArt.TOWER_ELEVATION - 30)
const FLAG_OUTLINE := Color("#2a2238")
const FLAG_POLE := Color("#b06f3c")
const MOB_COLOUR := Color("#9c54c4")
const NEUTRAL_COLOUR := Color("#c4c4cc")
const GARRISON_WARNING := "Defeat the garrison to claim this ruin"

## Placement id -> {"side": the side the progress belongs to, "progress": s}.
## Only towers with progress above 0 are listed.
var progress: Dictionary = {}
## Placement id -> its `team` flag cells; refreshed on ground_changed.
var _towers: Dictionary = {}
var _castle_ids: Array[int] = []
var _foundation_ids: Array[int] = []
var _breached := {}
var _flags := Node2D.new()
var _ruins
var _blocked_castle := 0
var _siege_notice := ""
var _siege_notice_id := 0
@onready var _map: TileMap = get_node_or_null("../worldMap")
@onready var _mobs: Node = get_node_or_null("../Mobs")
@onready var _sieges: SiegeWindows = get_node_or_null("../SiegeWindows")


func _ready() -> void:
	z_index = 10  # over the flag and wall layers
	# Progress changes every tick. Redraw cloth only on structure or roster changes.
	_flags.z_index = 2  # Above the breach cracks drawn at world z = 11.
	_flags.texture_filter = TEXTURE_FILTER_NEAREST
	_flags.draw.connect(_draw_flags)
	add_child(_flags)
	var sessions := PlayerAppearance.sessions_for(self)
	if sessions != null:
		sessions.appearances_changed.connect(_refresh_colours)
	if _map != null and _map.has_signal("ground_changed"):
		_ruins = RuinedSites.for_map(_map)
		_map.ground_changed.connect(_on_ground_changed)
		_map._structures.health_display_changed.connect(_refresh_breached_flags)
	_refresh_towers()
	_refresh_breached_flags()


func _on_ground_changed(_cells: Rect2i) -> void:
	_refresh_towers()
	for id in progress.keys():
		if not _towers.has(id):
			progress.erase(id)
	_refresh_breached_flags()


func _refresh_towers() -> void:
	## One deep copy when the map's structures change; ticks read `_towers`.
	_castle_ids.clear()
	_foundation_ids.clear()
	if _map == null or _map._structures == null:
		_towers = {}
		return
	var placer: StructurePlacer = _map._structures
	_towers = placer.towers()
	for id: int in _towers:
		match placer.placement_details(id).get("name"):
			"castle":
				_castle_ids.append(id)
			"castle_foundation":
				_foundation_ids.append(id)


func _refresh_breached_flags() -> void:
	if _map == null:
		return
	var placer: StructurePlacer = _map._structures
	_breached = {}
	for id in _castle_ids:
		var castle := placer.placement_details(id)
		if not castle.get("start_castle", false) or castle.get("hp", 1) != 0:
			continue
		_breached[id] = _towers[id]
	_refresh_colours()


func _refresh_colours() -> void:
	_flags.queue_redraw()
	queue_redraw()


func _physics_process(delta: float) -> void:
	var changed := tick(delta)
	var blocked := _local_blocked_castle()
	var siege_changed := _update_siege_notice()
	if changed or blocked != _blocked_castle or siege_changed:
		_blocked_castle = blocked
		queue_redraw()


func tick(delta: float) -> bool:
	## Advance every tower by `delta` s. Returns whether any progress changed.
	## A client does not advance: it shows the host's snapshot.
	if _map == null:
		return false
	if Interaction.multiplayer_on(multiplayer) and not multiplayer.is_server():
		return false
	var placer: StructurePlacer = _map._structures
	var players := _player_list()
	var changed := false
	for id: int in _towers:
		var owner := placer.owner_of(id)
		if owner == StructurePlacer.OWNER_NEUTRAL and _ruins.is_pending_satellite(id):
			changed = progress.erase(id) or changed
			continue
		var allow_mobs := not id in _foundation_ids
		var castle := {}
		if id in _castle_ids:
			castle = placer.placement_details(id)
			var home: bool = castle.get("start_castle", false)
			var protected := _sieges != null and _sieges.home_protected(castle)
			if home and (castle.get("hp", 1) > 0 or protected):
				changed = progress.erase(id) or changed
				continue
			allow_mobs = home or owner != StructurePlacer.OWNER_NEUTRAL
		var sides := sides_near(_centre(_towers[id][0]), players, allow_mobs)
		if not sides.is_empty() and _ruins.living_defenders(id) > 0:
			changed = progress.erase(id) or changed
			continue
		if _sieges != null and not castle.is_empty() and sides.size() == 1 and not sides.has(owner):
			_sieges.declare_on_attack(castle, sides.keys()[0])
		changed = _step(placer, id, owner, sides, delta) or changed
	for id in progress.keys():
		if not _towers.has(id):
			progress.erase(id)
	if changed and Interaction.multiplayer_on(multiplayer) and multiplayer.is_server():
		receive_capture_state.rpc(capture_snapshot(), true)
	return changed


func capture_snapshot() -> Array:
	## `[id, owner, side, progress]` for every flag tower. Progress is 0 and
	## side is the owner when nobody is capturing. The join snapshot and each
	## live update use this.
	_refresh_towers()
	if _map == null or _map._structures == null:
		return []
	var placer: StructurePlacer = _map._structures
	var out := []
	for id: int in _towers:
		var owner := placer.owner_of(id)
		var state: Dictionary = progress.get(id, {})
		out.append([id, owner, int(state.get("side", owner)), float(state.get("progress", 0.0))])
	return out


func sync_to_peer(peer_id: int) -> void:
	## Host: send the current owner and progress to a peer that just joined.
	if multiplayer.is_server():
		receive_capture_state.rpc_id(peer_id, capture_snapshot())
		if _sieges != null:
			_sieges.sync_to_peer(peer_id)


func sync_ruins_to_peer(peer_id: int) -> void:
	if multiplayer.is_server() and _ruins != null:
		receive_ruin_membership.rpc_id(peer_id, _ruins.snapshot())


@rpc("authority", "reliable", "call_remote")
func receive_ruin_membership(rows: Array) -> void:
	if multiplayer.get_remote_sender_id() != 1 or _ruins == null:
		return
	_ruins.restore(rows)
	progress.clear()
	_refresh_colours()
	_map.player_spawned = true


@rpc("authority", "reliable", "call_remote")
func receive_ruin_claim(id: int, batch: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1 or _ruins == null:
		return
	if _ruins.apply_claim(batch) and _towers.has(id):
		progress.erase(id)
		_play_capture_cue(id)


@rpc("authority", "reliable", "call_remote")
func receive_capture_state(entries: Array, live := false) -> void:
	## Owner and progress the host decided. Ignored unless peer 1 sent it.
	if multiplayer.get_remote_sender_id() != 1:
		return
	if _map == null or _map._structures == null:
		return
	var seen := {}
	for entry in entries:
		if not entry is Array or entry.size() < 4:
			continue
		var id := int(entry[0])
		var owner := int(entry[1])
		var side := int(entry[2])
		var prog := float(entry[3])
		seen[id] = true
		if _towers.has(id) and _map._structures.owner_of(id) != owner:
			# Group ownership arrives as a reliable batch before this snapshot.
			if _ruins.is_pending_castle(id) or _ruins.is_pending_satellite(id):
				continue
			_capture(_map._structures, id, owner, live)
		if prog <= 0.0:
			progress.erase(id)
		else:
			progress[id] = {"side": side, "progress": prog}
	for id in progress.keys():
		if not seen.has(id):
			progress.erase(id)
	queue_redraw()


func _step(placer: StructurePlacer, id: int, owner: int, sides: Dictionary, delta: float) -> bool:
	var state: Dictionary = progress.get(id, {"side": owner, "progress": 0.0})
	var before: float = state["progress"]
	var attackers := sides.keys().filter(func(s: int) -> bool: return s != owner)
	if sides.has(owner) or attackers.size() >= 2:
		return false  # held by a defender, or contested
	if attackers.size() == 1 and (state["side"] == attackers[0] or before <= 0.0):
		state = {"side": attackers[0], "progress": before + delta}
	else:
		state["progress"] = maxf(0.0, before - delta)
	if state["progress"] >= CAPTURE_TIME:
		var conqueror: int = state["side"]
		if _ruins.is_pending_castle(id):
			var batch: Dictionary = _ruins.claim(id, conqueror)
			if batch.is_empty():
				progress.erase(id)
				return true
			if Interaction.multiplayer_on(multiplayer):
				receive_ruin_claim.rpc(id, batch)
			var health := (
				get_parent().get_node_or_null(NodePath("%d/Health" % conqueror)) as PlayerHealth
			)
			if health != null:
				health.grant_armour(2)
				health.set_bombs(health.bombs + 2)
			_play_capture_cue(id)
		else:
			_capture(placer, id, conqueror, true)
		if conqueror > 0 and id in _castle_ids:
			var points := get_node_or_null("../../Points") as Points
			if points != null:
				points.award_conquest(conqueror, placer.placement_details(id)["anchor"])
		progress.erase(id)
	elif state["progress"] <= 0.0:
		progress.erase(id)
	else:
		progress[id] = state
	return state["progress"] != before


func _capture(placer: StructurePlacer, id: int, owner: int, play_cue: bool) -> void:
	if _sieges != null and id in _castle_ids:
		_sieges.close(placer.placement_details(id)["anchor"])
	placer.set_owner(id, owner)
	_flags.queue_redraw()
	if id in _castle_ids and placer.placement_details(id).get("start_castle", false):
		var health: BuildingHealth = $"../BuildingHealth"
		placer.set_building_hp(id, health.max_hp(id))
	if play_cue:
		_play_capture_cue(id)


func _play_capture_cue(id: int) -> void:
	_flags.queue_redraw()
	var cue := AudioStreamPlayer2D.new()
	cue.stream = CAPTURE_CUE
	cue.bus = &"SFX"
	cue.volume_db = -9.0
	cue.max_distance = 320.0
	cue.position = to_local(_centre(_towers[id][0]))
	cue.autoplay = true
	cue.finished.connect(cue.queue_free)
	add_child(cue)


func _player_list() -> Array:
	## Living peer-named player bodies under World (one scan per tick).
	var out: Array = []
	var world := get_parent()
	if world == null:
		return out
	for node in world.get_children():
		if node is CharacterBody2D and Mob.is_alive(node) and str(node.name).is_valid_int():
			out.append(node)
	return out


func sides_near(centre: Vector2, players: Variant = null, allow_mobs := true) -> Dictionary:
	## Side -> true for every living player and live mob within CAPTURE_RADIUS
	## of `centre` (world px). Pass the list from `_player_list` so a tick
	## scans World children once; omit it for a one-off call.
	var out := {}
	var list: Array = players if players is Array else _player_list()
	for node in list:
		if node.global_position.distance_to(centre) <= CAPTURE_RADIUS:
			out[int(str(node.name))] = true
	if allow_mobs and _mobs != null:
		for node in _mobs.get_children():
			if (
				node is Mob
				and node.state != Mob.State.DYING
				and node.global_position.distance_to(centre) <= CAPTURE_RADIUS
			):
				out[StructurePlacer.OWNER_MOBS] = true
	return out


func _centre(cell: Vector2i) -> Vector2:
	return _map.to_global(_map.map_to_local(cell))


func _local_blocked_castle() -> int:
	if _ruins == null:
		return 0
	var player := get_parent().get_node_or_null(str(multiplayer.get_unique_id())) as Node2D
	if player == null or not Mob.is_alive(player):
		return 0
	for id in _castle_ids:
		if (
			player.global_position.distance_to(_centre(_towers[id][0])) <= CAPTURE_RADIUS
			and _ruins.living_defenders(id) > 0
		):
			return id
	return 0


func siege_encounters(player: Node2D, wanted: int) -> int:
	if _sieges == null or not is_instance_valid(player) or not Mob.is_alive(player):
		return 0
	var peer_id := multiplayer.get_unique_id()
	var cell := _map.local_to_map(_map.to_local(player.global_position))
	var encountered := 0
	for castle_id in _castle_ids:
		var castle: Dictionary = _map._structures.placement_details(castle_id)
		if not SiegeWindows.is_home(castle):
			continue
		var anchor: Vector2i = castle["anchor"]
		if castle["owner"] == peer_id:
			if wanted & SiegeEncounter.OWN_HOME_UNDER_SIEGE and _sieges.is_active(anchor):
				encountered |= SiegeEncounter.OWN_HOME_UNDER_SIEGE
		elif (
			wanted & SiegeEncounter.PROTECTED_PERIMETER
			and SiegeWindows.in_perimeter(anchor, cell)
			and _sieges.home_protected(castle)
		):
			encountered |= SiegeEncounter.PROTECTED_PERIMETER
		if encountered == wanted:
			break
	return encountered


func _update_siege_notice() -> bool:
	var id := 0
	var message := ""
	var player := get_parent().get_node_or_null(str(multiplayer.get_unique_id())) as Node2D
	if _sieges != null and player != null and Mob.is_alive(player):
		for castle_id in _castle_ids:
			var centre := _centre(_towers[castle_id][0])
			if player.global_position.distance_to(centre) > CAPTURE_RADIUS * 2.0:
				continue
			var castle: Dictionary = _map._structures.placement_details(castle_id)
			if _sieges.home_protected(castle):
				message = "Offline home protected"
			else:
				var mins := ceili(_sieges.remaining(castle["anchor"]) / 60.0)
				if mins > 0:
					message = "Siege open · %d min" % mins
			if not message.is_empty():
				id = castle_id
				break
	var changed := id != _siege_notice_id or message != _siege_notice
	_siege_notice_id = id
	_siege_notice = message
	return changed


func _draw_notice(id: int, message: String) -> void:
	var at := to_local(_centre(_towers[id][0])) + Vector2(0, 27)
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	at.x -= width * 0.5
	draw_rect(Rect2(at + Vector2(-4, -11), Vector2(width + 8, 15)), BAR_BACK)
	draw_string(font, at, message, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)


func _draw() -> void:
	if _map == null:
		return
	if _towers.has(_blocked_castle):
		_draw_notice(_blocked_castle, GARRISON_WARNING)
	elif _towers.has(_siege_notice_id):
		_draw_notice(_siege_notice_id, _siege_notice)
	for id: int in progress:
		if not _towers.has(id):
			continue
		var at := to_local(_centre(_towers[id][0])) + BAR_OFFSET
		if _map._structures.placement_details(id).get("name") == StructureArt.TOWER:
			# Clear the roof and leave space below for the building health bar.
			at += ROOF_FLAG_OFFSET
		var part: float = progress[id]["progress"] / CAPTURE_TIME
		draw_rect(Rect2(at - Vector2.ONE, BAR_SIZE + Vector2(2, 2)), BAR_BACK)
		draw_rect(
			Rect2(at, Vector2(BAR_SIZE.x * part, BAR_SIZE.y)), _side_colour(progress[id]["side"])
		)


func _side_colour(side: int) -> Color:
	if side <= 0:
		return MOB_COLOUR if side == StructurePlacer.OWNER_MOBS else NEUTRAL_COLOUR
	return PlayerAppearance.cloth(PlayerAppearance.for_node(self, side)["color"])[1]


func _draw_flags() -> void:
	for id: int in _towers:
		if _ruins.is_occupied(id):
			var cell: Vector2i = _towers[id][0]
			if _map.is_drawn(cell):
				_draw_garrison_flag(to_local(_centre(cell)) + Vector2(12, -16))
			continue
		if id in _castle_ids and not _breached.has(id):
			continue
		var owner: int = _map._structures.owner_of(id)
		for cell: Vector2i in _towers[id]:
			var at := to_local(_centre(cell))
			if _breached.has(id):
				if _map.is_drawn(cell):
					_draw_dropped_flag(at, owner)
				continue
			# The tower sprite hides the collision tile. Stamp it on the finial.
			if _map._structures.placement_details(id).get("name") == StructureArt.TOWER:
				at += ROOF_FLAG_OFFSET
				var tile: Vector2i = _map._structures.object_at(cell)
				_flags.draw_texture_rect_region(
					FLAG_ATLAS,
					Rect2(at - Vector2(8, 8), Vector2(16, 16)),
					Rect2(tile * 16, Vector2(16, 16))
				)
			elif not _map.is_drawn(cell):
				continue
			if owner > 0:
				_draw_cloth(at + Vector2(0, -6), owner)


func _draw_garrison_flag(at: Vector2) -> void:
	_flags.draw_rect(Rect2(at - Vector2(1, 1), Vector2(15, 13)), FLAG_OUTLINE)
	_flags.draw_rect(Rect2(at, Vector2(13, 11)), MOB_COLOUR)
	_flags.draw_line(at + Vector2(4, 3), at + Vector2(8, 7), Color.WHITE)
	_flags.draw_line(at + Vector2(8, 3), at + Vector2(4, 7), Color.WHITE)
	_flags.draw_line(at + Vector2(0, 11), at + Vector2(0, 16), FLAG_POLE)


func _draw_dropped_flag(at: Vector2, owner: int) -> void:
	_flags.draw_line(at + Vector2(-7, 4), at + Vector2(6, 1), FLAG_OUTLINE, 3.0)
	_flags.draw_line(at + Vector2(-7, 4), at + Vector2(6, 1), FLAG_POLE, 1.0)
	if owner > 0:
		_draw_cloth(at + Vector2(-2, -1), owner)
		return
	var polygon := PackedVector2Array(
		[at + Vector2(-2, 2), at + Vector2(6, 0), at + Vector2(7, 4), at + Vector2(0, 5)]
	)
	_flags.draw_colored_polygon(
		polygon, Color("#3d3a5c") if owner == StructurePlacer.OWNER_MOBS else NEUTRAL_COLOUR
	)
	polygon.append(polygon[0])
	_flags.draw_polyline(polygon, FLAG_OUTLINE, 1.0)


func _draw_cloth(at: Vector2, owner: int) -> void:
	var appearance := PlayerAppearance.for_node(self, owner)
	var ramp := PlayerAppearance.cloth(appearance["color"])
	var mask := PlayerAppearance.emblem_mask(appearance["emblem"])
	_flags.draw_rect(Rect2(at, Vector2(11, 11)), FLAG_OUTLINE)
	_flags.draw_rect(Rect2(at + Vector2.ONE, Vector2(9, 9)), ramp[0])
	_flags.draw_rect(Rect2(at + Vector2.ONE, Vector2(8, 1)), ramp[2])
	_flags.draw_rect(Rect2(at + Vector2(1, 2), Vector2(8, 7)), ramp[1])
	var ink := FLAG_OUTLINE if ramp[1].get_luminance() > 0.3 else Color("#fff5d6")
	for bit in PlayerAppearance.PIXEL_COUNT:
		if mask & (1 << bit):
			var pixel := Vector2(bit % 7, floori(bit / 7.0))
			_flags.draw_rect(Rect2(at + Vector2(2, 2) + pixel, Vector2.ONE), ink)
