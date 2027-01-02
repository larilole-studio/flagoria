class_name BombThrows
extends Node2D
## The host advances each throw through flight, fuse and blast. Peers animate
## the flight locally and switch sprites on the host's reliable phase RPCs.

enum Phase { FLIGHT, FUSE, BLAST }

const ORIGIN_LIMIT := 24.0
const PHASE_EPSILON := 0.000001
const POT_IDLE := preload("res://art/items/bomb/pot_idle.png")
const POT_FUSE := preload("res://art/items/bomb/pot_fuse.png")
const POT_SIZE := Vector2(16, 16)
const WorldMap := preload("res://Scripts/world/TileMap.gd")


class Pot:
	var sender_id: int
	var origin: Vector2
	var end: Vector2
	var travel: float
	var fuse: float
	var radius: float
	var damage: int
	var phase := Phase.FLIGHT
	var phase_started := 0.0

	func age_at(now: float) -> float:
		return now - phase_started


var _pots: Dictionary[int, Pot] = {}
var _cooldown_until: Dictionary[int, int] = {}
var _next_id := 0
var _simulation_seconds := 0.0

@onready var _map: WorldMap = $"../worldMap"
@onready var _structures: StructureRequests = $"../StructureRequests"
@onready var _buildings: BuildingHealth = $"../BuildingHealth"
@onready var _draws := DisplayServer.get_name() != "headless"


func _ready() -> void:
	multiplayer.peer_disconnected.connect(func(peer: int): _cooldown_until.erase(peer))


func nearest_enemy(thrower: Node2D, origin: Vector2) -> Node2D:
	var nearest: Node2D
	var max_range: float = Tuning.value(&"bomb.max_range")
	var best_distance := max_range * max_range
	var sender_id := str(thrower.name).to_int()
	for container in [get_parent(), $"../Mobs", $"../Soldiers"]:
		for candidate in container.get_children():
			if candidate == thrower or not _is_enemy(candidate, sender_id):
				continue
			var distance: float = origin.distance_squared_to(candidate.global_position)
			if distance <= best_distance:
				best_distance = distance
				nearest = candidate
	return nearest


func auto_reach(thrower: Node2D, origin: Vector2, facing: Vector2) -> Vector2:
	var target := nearest_enemy(thrower, origin)
	if target != null:
		return target.global_position - origin
	# With no enemy in range, send the pot 60% of max range along the hero's facing.
	return facing * float(Tuning.value(&"bomb.max_range")) * 0.6


func _is_enemy(candidate: Node, sender_id: int) -> bool:
	if candidate is Soldier and candidate.owner_peer == sender_id:
		return false
	if candidate is Mob:
		return candidate.state != Mob.State.DYING
	if candidate is CharacterBody2D:
		var health := candidate.get_node_or_null("Health") as PlayerHealth
		return health != null and not health.is_dead()
	return false


func send_throw(origin: Vector2, reach: Vector2) -> void:
	if multiplayer.is_server():
		resolve(multiplayer.get_unique_id(), origin, reach)
	elif Interaction.multiplayer_on(multiplayer):
		request_throw.rpc_id(1, origin, reach)


@rpc("any_peer", "call_remote", "reliable")
func request_throw(origin: Vector2, reach: Vector2) -> void:
	if ServerRequestBudget.allow_remote(get_parent(), ServerRequestBudget.Action.BOMB):
		resolve(multiplayer.get_remote_sender_id(), origin, reach)


func resolve(sender_id: int, origin: Vector2, reach: Vector2) -> bool:
	if not multiplayer.is_server():
		return false
	var body := get_node_or_null("../" + str(sender_id)) as CharacterBody2D
	var health := body.get_node_or_null("Health") as PlayerHealth if body != null else null
	if health == null or health.is_dead() or health.bombs == 0:
		return false
	var now := Time.get_ticks_msec()
	var start := body.to_global(AttackAim.ORIGIN)
	if (
		now < _cooldown_until.get(sender_id, 0)
		or not origin.is_finite()
		or origin.distance_to(body.global_position) > ORIGIN_LIMIT
		or not is_finite(reach.length_squared())
	):
		return false
	var end := BombShot.landing(start, reach, Tuning.value(&"bomb.max_range"))
	if not _valid_landing(end):
		return false
	health.set_bombs(health.bombs - 1)
	_cooldown_until[sender_id] = now + roundi(Tuning.value(&"bomb.cooldown_seconds") * 1000.0)
	_next_id += 1
	var radius: float = Tuning.value(&"bomb.blast_radius")
	show_throw.rpc(_next_id, start, end, BombShot.travel_seconds(start.distance_to(end)), radius)
	var pot := _pots[_next_id]
	pot.sender_id = sender_id
	pot.fuse = Tuning.value(&"bomb.fuse_seconds")
	pot.radius = radius
	pot.damage = int(Tuning.value(&"bomb.damage"))
	return true


func is_ready(sender_id: int) -> bool:
	return Time.get_ticks_msec() >= _cooldown_until.get(sender_id, 0)


func fuse_radius() -> float:
	for pot in _pots.values():
		if pot.phase == Phase.FUSE:
			return pot.radius
	return 0.0


func has_phase(phase: Phase) -> bool:
	for pot in _pots.values():
		if pot.phase == phase:
			return true
	return false


@rpc("authority", "call_local", "reliable")
func show_throw(id: int, origin: Vector2, end: Vector2, travel: float, radius: float) -> void:
	var pot := Pot.new()
	pot.origin = origin
	pot.end = end
	pot.travel = travel
	pot.radius = radius
	pot.phase_started = _simulation_seconds
	_pots[id] = pot


@rpc("authority", "call_local", "reliable")
func show_landing(id: int) -> void:
	if _pots.has(id):
		_pots[id].phase = Phase.FUSE
		_pots[id].phase_started = _simulation_seconds


@rpc("authority", "call_local", "reliable")
func show_blast(id: int, radius: float) -> void:
	if _pots.has(id):
		_pots[id].phase = Phase.BLAST
		_pots[id].phase_started = _simulation_seconds
		_pots[id].radius = radius


func _physics_process(delta: float) -> void:
	_simulation_seconds += delta
	if _pots.is_empty():
		return
	var host := multiplayer.is_server()
	for id in _pots.keys():
		var pot := _pots[id]
		var age: float = pot.age_at(_simulation_seconds) + PHASE_EPSILON
		match pot.phase:
			Phase.FLIGHT:
				if host and pot.sender_id > 0 and age >= pot.travel:
					show_landing.rpc(id)
			Phase.FUSE:
				if host and pot.sender_id > 0 and age >= pot.fuse:
					_blast(pot)
					show_blast.rpc(id, pot.radius)
			Phase.BLAST:
				if age >= BombShot.TIMING.blast_seconds:
					_pots.erase(id)
	if _draws:
		queue_redraw()


func _draw() -> void:
	for pot in _pots.values():
		var point := to_local(pot.end)
		var age: float = pot.age_at(_simulation_seconds)
		match pot.phase:
			Phase.FLIGHT:
				point = to_local(BombShot.arc_point(pot.origin, pot.end, age / pot.travel))
				draw_pot(self, point, false)
			Phase.FUSE:
				draw_warning(self, point, pot.radius)
				draw_pot(self, point, true)
			Phase.BLAST:
				draw_burst(
					self, point, pot.radius, clampf(age / BombShot.TIMING.blast_seconds, 0.0, 1.0)
				)


static func draw_pot(canvas: Node2D, point: Vector2, fused: bool) -> void:
	var texture := POT_FUSE if fused else POT_IDLE
	canvas.draw_texture_rect(texture, Rect2(point - POT_SIZE / 2.0, POT_SIZE), false)


static func draw_warning(canvas: Node2D, center: Vector2, radius: float) -> void:
	# A dashed red-orange ring, same flattened ellipse as the blast, distinct
	# from the thrower's filled orange aim preview.
	var radii := BombShot.radii(radius)
	var zoom := canvas.get_global_transform_with_canvas().get_scale().x
	var px := 1.0 / zoom if zoom > 0.0 else 1.0
	var segments := 20
	var color := Color(1.0, 0.22, 0.08, 0.92)
	for i in segments:
		var from := center + Vector2.from_angle(TAU * i / segments) * radii
		var to := center + Vector2.from_angle(TAU * (i + 0.55) / segments) * radii
		canvas.draw_line(from, to, color, 2.0 * px, true)


static func draw_burst(canvas: Node2D, center: Vector2, radius: float, t: float) -> void:
	var spread := BombShot.radii(radius) * lerpf(0.2, 0.85, t)
	for i in 12:
		var point := center + Vector2.from_angle(TAU * i / 12.0) * spread
		var color := Color(1.0, 0.52 if i % 2 == 0 else 0.82, 0.16, 1.0 - t)
		canvas.draw_rect(Rect2(point.round() - Vector2.ONE * 2.0, Vector2(4, 4)), color)
	canvas.draw_circle(center, lerpf(8.0, 2.0, t), Color(1.0, 0.84, 0.34, 1.0 - t))


func _valid_landing(point: Vector2) -> bool:
	if not point.is_finite():
		return false
	var extent := _map.archipelago_world_extent
	if _map.archipelago_spacing <= 0 or extent <= 0:
		return true
	var cell := _map.local_to_map(_map.to_local(point))
	return absi(cell.x) <= extent and absi(cell.y) <= extent


func _blast(pot: Pot) -> void:
	for player in get_parent().get_children():
		if not player is CharacterBody2D or str(player.name) == str(pot.sender_id):
			continue
		var health := player.get_node_or_null("Health") as PlayerHealth
		if health != null and BombShot.contains(pot.end, pot.radius, player.global_position):
			health.take_damage(pot.damage)
	for container in [$"../Mobs", $"../Soldiers"]:
		for mob in container.get_children():
			if mob is Mob and BombShot.contains(pot.end, pot.radius, mob.global_position):
				mob.take_hit(pot.sender_id, pot.damage)
	_blast_cells(pot)


func _blast_cells(pot: Pot) -> void:
	var buildings := {}
	var trees: Array[Vector2i] = []
	var radii := BombShot.radii(pot.radius)
	var first := _map.local_to_map(_map.to_local(pot.end - radii))
	var last := _map.local_to_map(_map.to_local(pot.end + radii))
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var center := _map.to_global(_map.map_to_local(cell))
			if not BombShot.contains(pot.end, pot.radius, center):
				continue
			if pot.damage > 0 and _map.tree_cuts.blast_tree(cell):
				trees.append(cell)
			var id := _buildings.placement_at(center)
			if id > 0:
				buildings[id] = true
			if _map.has_wall(cell):
				_structures.host_damage_wall(cell, pot.damage * 3)
	for id: int in buildings:
		_buildings.host_damage(id, pot.damage, pot.sender_id)
	if not trees.is_empty() and Interaction.multiplayer_on(multiplayer):
		apply_tree_blast.rpc(trees)


@rpc("authority", "call_remote", "reliable")
func apply_tree_blast(cells: Array[Vector2i]) -> void:
	for cell in cells:
		_map.tree_cuts.blast_tree(cell)
