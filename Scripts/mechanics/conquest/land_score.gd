class_name LandScore
extends Node2D

signal defense_tapped(entry: Dictionary)

const RING := Color(0.98, 0.86, 0.32, 0.95)
const RING_FILL := Color(0.98, 0.86, 0.32, 0.16)
const RANGE_HOLD_MS := 400

static var range_cells := 5
static var enabled := true

@export var points_path := NodePath("../../Points")
@export var map_path := NodePath("../worldMap")
@export var cities_path := NodePath("../Cities")

var selected_tower := -1
var recounts := 0
var _press: InputEventScreenTouch
var _pressed_id := -1
var _hold_deadline_ms := 0
var _seen := {}
var _cached_counts := {}
var _cache_token := ""
@onready var _map: TileMap = get_node_or_null(map_path)
@onready var _cities: Cities = get_node_or_null(cities_path)
@onready var _interaction: Interaction = get_node_or_null("../Interaction")
@onready var _menu := get_node_or_null("../../CanvasLayer1/InGameMenu")


func _ready() -> void:
	z_index = 12
	if _map != null:
		_map._structures.flags_removed.connect(_validate_selection)


func _physics_process(_delta: float) -> void:
	tick()
	if selected_tower >= 0:
		queue_redraw()


func _process(_delta: float) -> void:
	if selected_tower >= 0 and _interaction != null and _interaction.build.tracks_pointer():
		clear_selection()
	if _press == null or _hold_deadline_ms == 0:
		return
	if _input_blocked():
		_press = null
	elif Time.get_ticks_msec() >= _hold_deadline_ms:
		_hold_deadline_ms = 0
		_activate_press(_press.position, true)


func tick() -> void:
	if not enabled or not multiplayer.is_server():
		return
	var points: Points = get_node_or_null(points_path)
	if points == null or _map == null or _cities == null or _map._structures == null:
		return
	_cities.tick()
	var counts := covered_counts()
	var peers := {}
	for id in counts:
		peers[int(id)] = true
	for id in _seen:
		peers[int(id)] = true
	for id in peers:
		var cells := int(counts.get(id, 0))
		points.set_land(int(id), cells)
		if cells > 0:
			_seen[int(id)] = true
		else:
			_seen.erase(int(id))


func covered_of(peer_id: int) -> int:
	return int(covered_counts().get(peer_id, 0))


func covers_cell(owner: int, cell: Vector2i) -> bool:
	if owner <= 0 or _map == null or _cities == null or _map._structures == null:
		return false
	for city_id in _cities.cities:
		if _cities.owner_of(city_id) == owner and _cities.cities[city_id]["interior"].has(cell):
			return _in_disk(cell, _flag_origins().get(owner, []), range_cells * range_cells)
	return false


func covered_counts() -> Dictionary:
	var out := {}
	if _map == null or _cities == null or _map._structures == null:
		return out
	var token := _score_token()
	if token != "" and token == _cache_token:
		return _cached_counts.duplicate()
	recounts += 1
	var origins := _flag_origins()
	var r2 := range_cells * range_cells
	for city_id in _cities.cities:
		var owner := _cities.owner_of(int(city_id))
		if owner <= 0 or not origins.has(owner):
			continue
		var seen: Dictionary = out.get(owner, {})
		for cell in _cities.cities[city_id]["interior"]:
			if seen.has(cell):
				continue
			if _in_disk(cell, origins[owner], r2):
				seen[cell] = true
		out[owner] = seen
	var counts := {}
	for owner in out:
		counts[int(owner)] = int(out[owner].size())
	_cached_counts = counts.duplicate()
	_cache_token = token
	return counts


func _flag_origins() -> Dictionary:
	var origins := {}
	var towers: Dictionary = _map._structures.towers()
	var placed: Dictionary = _map._structures.placements()
	for id in towers:
		var entry: Dictionary = placed.get(id, {})
		var owner := int(entry.get("owner", 0))
		if owner <= 0 or entry.get("name") == BuildCosts.CASTLE_FOUNDATION:
			continue
		if not origins.has(owner):
			origins[owner] = []
		origins[owner].append_array(towers[id])
	return origins


func _score_token() -> String:
	if _cities == null:
		return ""
	return "%d:%d:%d" % [range_cells, _cities._stamp, _cities.cities.size()]


func select_cell(cell: Vector2i) -> int:
	return _select_tower(_tower_at(cell))


func _select_tower(id: int) -> int:
	if id != selected_tower:
		selected_tower = id
		queue_redraw()
	return id


func clear_selection() -> void:
	if selected_tower >= 0:
		selected_tower = -1
		queue_redraw()


func _validate_selection() -> void:
	if selected_tower >= 0 and not _map._structures.towers().has(selected_tower):
		clear_selection()


func ring_radius_px() -> float:
	var tile := 16.0
	if _map != null and _map.tile_set != null:
		tile = float(_map.tile_set.tile_size.x)
	return float(range_cells) * tile


func selected_firing_range() -> float:
	if selected_tower < 0 or _map == null or _map._structures == null:
		return 0.0
	if _map._structures.owner_of(selected_tower) != multiplayer.get_unique_id():
		return 0.0
	var guns := get_node_or_null("../TowerGuns") as TowerGuns
	var placement: Dictionary = _map._structures.placement_details(selected_tower)
	if guns == null or placement.is_empty():
		return 0.0
	return guns.firing_range(placement["name"], placement.get("upgrade_level", 0))


func targets_defense(position: Vector2) -> bool:
	return not _input_blocked() and not _defense_at(position).is_empty()


func _input(event: InputEvent) -> void:
	if _press == null:
		return
	if event is InputEventScreenDrag and event.index == _press.index:
		if event.position.distance_to(_press.position) > Interaction.DRAG_START:
			_hold_deadline_ms = 0
	elif event is InputEventScreenTouch:
		if event.pressed and event.index != _press.index:
			_press = null
		elif not event.pressed and event.index == _press.index:
			var pending: bool = (
				_hold_deadline_ms > 0
				and not event.canceled
				and event.position.distance_to(_press.position) <= Interaction.DRAG_START
				and not _input_blocked()
				and not _interaction.touch_on_hud(event.position)
			)
			var held := Time.get_ticks_msec() >= _hold_deadline_ms
			_press = null
			_hold_deadline_ms = 0
			if pending and _activate_press(event.position, held):
				get_viewport().set_input_as_handled()


func _activate_press(position: Vector2, held: bool) -> bool:
	var entry := _defense_at(position)
	if entry.get("id", -1) != _pressed_id:
		return false
	if held:
		_select_tower(-1 if selected_tower == _pressed_id else _pressed_id)
	else:
		defense_tapped.emit(entry)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventScreenTouch or not event.pressed or event.canceled:
		return
	if _press != null or _input_blocked() or _interaction.touch_on_hud(event.position):
		return
	var entry := _defense_at(event.position)
	if entry.is_empty():
		clear_selection()
		return
	_press = event
	_pressed_id = entry["id"]
	_hold_deadline_ms = Time.get_ticks_msec() + RANGE_HOLD_MS
	get_viewport().set_input_as_handled()


func _input_blocked() -> bool:
	if (
		_map == null
		or _interaction == null
		or not is_instance_valid(_interaction.player)
		or _interaction.build.tracks_pointer()
		or (_menu != null and _menu.is_open())
		or HudLayoutVisual.blocks_hud_actions()
	):
		return true
	var parchment := get_tree().get_first_node_in_group(ParchmentMap.GROUP)
	var zoom := _interaction.player.get_node_or_null("Camera2D/MapZoom")
	return (parchment != null and parchment.is_open()) or (zoom != null and zoom.is_pinching())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_press = null
		_hold_deadline_ms = 0


func _defense_at(position: Vector2) -> Dictionary:
	var world_pos := _interaction.to_world(position)
	var entry := StructureTap.placement_at(_map, world_pos)
	var kind: String = entry.get("name", "")
	if kind == BuildCosts.CASTLE or DefenseStats.TYPES.has(kind):
		return entry
	var cell := _map.local_to_map(_map.to_local(world_pos))
	return _map._structures.placement_details(_tower_at(cell))


func _draw() -> void:
	if selected_tower < 0 or _map == null or _map._structures == null:
		return
	var towers: Dictionary = _map._structures.towers()
	if not towers.has(selected_tower) or towers[selected_tower].is_empty():
		return
	var flag: Vector2i = towers[selected_tower][0]
	var centre := to_local(_map.to_global(_map.map_to_local(flag)))
	var radius := ring_radius_px()
	draw_circle(centre, radius, RING_FILL)
	draw_arc(centre, radius, 0.0, TAU, 64, RING, 2.0, true)
	TowerGuns.draw_range(self, centre, selected_firing_range())


func _tower_at(cell: Vector2i) -> int:
	if _map == null or _map._structures == null:
		return -1
	if _map.structure_placement_at(cell).get("name") == BuildCosts.CASTLE_FOUNDATION:
		return -1
	var towers: Dictionary = _map._structures.towers()
	for id in towers:
		for flag in towers[id]:
			if flag == cell:
				return int(id)
	return -1


func _in_disk(cell: Vector2i, flags: Array, r2: int) -> bool:
	for flag in flags:
		var d: Vector2i = cell - flag
		if d.x * d.x + d.y * d.y <= r2:
			return true
	return false
