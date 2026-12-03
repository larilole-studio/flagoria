class_name TowerGuns
extends Node2D
## Player-owned flag towers shoot hostile mobs, enemy soldiers and enemy players.
## The host applies each hit immediately. Every peer draws the arrow locally.
## The owner is read live each tick, so a capture shoots for the new peer.
## Cooldown and arrow flight are transient.
## Range, damage and cooldown come from the host's GameSettings.

const FLIGHT_TIME := 0.32
## A ray that starts on the flag hits the tower ring. Begin this far out,
## toward the target, so the shot can leave the ring.
const LOS_LEAD := 12.0
const ARROW_COLOR := Color(1.0, 0.9, 0.46)
const ARROW_LENGTH := 12.0
const RANGE_COLOR := Color(0.38, 0.91, 1.0, 0.94)


class Arrow:
	var from: Vector2
	var to: Vector2
	var duration: float
	var elapsed := 0.0

	func _init(start: Vector2, target: Vector2, flight_time: float) -> void:
		from = start
		to = target
		duration = flight_time

	func advance(delta: float) -> bool:
		elapsed = minf(elapsed + delta, duration)
		return elapsed < duration

	func tip() -> Vector2:
		return from.lerp(to, elapsed / duration)

	func opacity() -> float:
		return 1.0 - smoothstep(0.75, 1.0, elapsed / duration)


var arrows: Array[Arrow] = []
## Placement id -> seconds left before that tower may shoot again.
var _cooldown: Dictionary = {}
var _host_range := 0.0
@onready var _map: TileMap = get_node_or_null("../worldMap")
@onready var _mobs: MobSpawner = get_node_or_null("../Mobs")
@onready var _soldiers: SoldierRequests = get_node_or_null("../Soldiers")
@onready var _buildings: BuildingHealth = get_node_or_null("../BuildingHealth")


func _ready() -> void:
	z_index = 12
	if _buildings != null:
		_buildings.building_zeroed.connect(func(id: int) -> void: _cooldown.erase(id))


func _physics_process(delta: float) -> void:
	_advance_arrows(delta)
	if _serving():
		tick(delta)


func _serving() -> bool:
	return not (Interaction.multiplayer_on(multiplayer) and not multiplayer.is_server())


func firing_range(kind: String = DefenseStats.WOOD, level := 0) -> float:
	var base := _host_range
	if _serving():
		base = get_node("/root/GameSettings").tower_range
	return base + float(DefenseStats.for_kind(kind, level)["reach"]) if base > 0.0 else 0.0


func set_match_range(value: float) -> void:
	_host_range = value


func cooldown_remaining(id: int) -> float:
	return _cooldown.get(id, 0.0)


static func draw_range(canvas: Node2D, centre: Vector2, radius: float) -> void:
	if radius <= 0.0:
		return
	const DASHES := 32
	for index in DASHES:
		var angle := float(index) * TAU / DASHES
		canvas.draw_arc(centre, radius, angle, angle + 0.11, 4, RANGE_COLOR, 2.0, true)


func tick(delta: float) -> void:
	## One server step. A client does nothing: damage arrives on the health RPC.
	if _map == null or _map._structures == null:
		return
	if Interaction.multiplayer_on(multiplayer) and not multiplayer.is_server():
		return
	var settings := get_node_or_null("/root/GameSettings")
	if settings == null:
		return
	var reach := firing_range()
	var damage: int = int(settings.tower_damage)
	var wait: float = settings.tower_cooldown
	var placer: StructurePlacer = _map._structures
	var towers := placer.towers()
	var targets := _living_targets()
	var space := get_world_2d().direct_space_state if is_inside_tree() else null
	for id: int in towers:
		var left: float = float(_cooldown.get(id, 0.0)) - delta
		if left > 0.0:
			_cooldown[id] = left
			continue
		_cooldown.erase(id)
		var owner := placer.owner_of(id)
		if owner <= 0 or (_buildings != null and _buildings.hp(id) <= 0):
			continue
		var cells: Array = towers[id]
		if cells.is_empty():
			continue
		var centre := _centre(cells[0])
		var placement := placer.placement_details(id)
		var stats := DefenseStats.for_kind(placement["name"], placement.get("upgrade_level", 0))
		var target := _nearest(centre, owner, reach + float(stats["reach"]), targets)
		if target == null:
			continue
		var to: Vector2 = target.global_position
		var aim := to - centre
		if aim.length() <= LOS_LEAD or space == null:
			continue
		var from := centre + aim.normalized() * LOS_LEAD
		# The target's own body sits on the terrain layer. It is not cover:
		# the ray is the gap between the ring and that body.
		var exclude := []
		if target is CollisionObject2D:
			exclude.append(target.get_rid())
		if not AttackAim.clear_shot(space, from, to, exclude):
			continue  # a blocked ray does not spend the cooldown
		if not _damage(target, owner, damage + int(stats["damage"])):
			continue
		_cooldown[id] = wait + float(stats["cooldown"])
		show_arrow.rpc(from, to, FLIGHT_TIME)
	for id in _cooldown.keys():
		if not towers.has(id):
			_cooldown.erase(id)


func _living_targets() -> Array[Node2D]:
	var out: Array[Node2D] = []
	for node in get_parent().get_children():
		if node is CharacterBody2D and Mob.is_alive(node) and str(node.name).is_valid_int():
			out.append(node)
	if _mobs != null:
		for mob: Mob in _mobs.mobs():
			if (
				mob.mob_type != MobCatalog.TRADER
				and mob.state != Mob.State.DYING
				and not mob.is_queued_for_deletion()
			):
				out.append(mob)
	if _soldiers != null:
		for soldier: Soldier in _soldiers.soldiers():
			if soldier.state != Mob.State.DYING:
				out.append(soldier)
	return out


func _nearest(centre: Vector2, owner: int, reach: float, targets: Array[Node2D]) -> Node2D:
	var best: Node2D = null
	var best_d := reach
	for node in targets:
		if node is CharacterBody2D and str(node.name).to_int() == owner:
			continue
		if node is Soldier and node.owner_peer == owner:
			continue
		var d: float = node.global_position.distance_to(centre)
		if d <= best_d:
			best = node
			best_d = d
	return best


func _damage(target: Node2D, owner: int, damage: int) -> bool:
	if target is Mob:
		return target.take_hit(owner, damage)
	var health := target.get_node_or_null("Health") as PlayerHealth
	return health != null and health.take_damage(damage)


func _centre(cell: Vector2i) -> Vector2:
	return _map.to_global(_map.map_to_local(cell))


func _advance_arrows(delta: float) -> void:
	if arrows.is_empty():
		return
	for i in range(arrows.size() - 1, -1, -1):
		if not arrows[i].advance(delta):
			arrows.remove_at(i)
	queue_redraw()


@rpc("authority", "call_local", "reliable")
func show_arrow(from: Vector2, to: Vector2, flight_time: float) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if (sender != 0 and sender != 1) or flight_time <= 0.0:
		return
	arrows.append(Arrow.new(from, to, flight_time))
	queue_redraw()


func _draw() -> void:
	for arrow in arrows:
		var tip := to_local(arrow.tip())
		var direction := to_local(arrow.from).direction_to(to_local(arrow.to))
		var tail := tip - direction * ARROW_LENGTH
		var shoulders := tip - direction * 4.0
		var side := direction.orthogonal() * 2.5
		var color := Color(ARROW_COLOR, arrow.opacity())
		draw_line(tail, tip, color, 1.5, true)
		draw_polyline(
			PackedVector2Array([shoulders - side, tip, shoulders + side]), color, 1.5, true
		)
