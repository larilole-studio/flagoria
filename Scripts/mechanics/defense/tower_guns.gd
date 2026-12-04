class_name TowerGuns
extends Node2D
## Player-owned flag towers shoot hostile mobs, enemy soldiers and enemy players.
## The host resolves damage on arrival. Every peer draws the bolt locally.
## The owner is read live each tick, so a capture shoots for the new peer.
## Cooldown and arrow flight are transient.
## Range, damage and cooldown come from the host's GameSettings.

const BOLT_SPEED := 150.0
const IMPACT_TIME := 0.16
## Bound the chase if the target escapes or teleports.
const MAX_FLIGHT_TIME := 3.0
## A ray that starts on the flag hits the tower ring. Begin this far out,
## toward the target, so the shot can leave the ring.
const LOS_LEAD := 12.0


class Arrow:
	var id: int
	var from: Vector2
	var to: Vector2
	var position: Vector2
	var heading: Vector2
	var elapsed := 0.0
	var impact_age := -1.0
	var target_path: NodePath
	var target: Node2D
	var owner := 0
	var damage := 0

	func _init(shot_id: int, start: Vector2, goal: Vector2, path := NodePath()) -> void:
		id = shot_id
		from = start
		to = goal
		position = start
		heading = start.direction_to(goal)
		target_path = path

	func advance(delta: float) -> bool:
		elapsed += delta
		if position != to:
			heading = position.direction_to(to)
			position = position.move_toward(to, BOLT_SPEED * delta)
		return position == to

	func in_flight() -> bool:
		return impact_age < 0.0


var arrows: Array[Arrow] = []
var _next_arrow_id := 1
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
	if _serving():
		tick(delta)
	else:
		_advance_arrows(delta, false)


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
	DefenseSurveyArt.draw_range(canvas, centre, radius)


func tick(delta: float) -> void:
	## One server step. A client does nothing: damage arrives on the health RPC.
	if not _serving():
		return
	_advance_arrows(delta, true)
	if _map == null or _map._structures == null:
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
		var ray_start := centre + aim.normalized() * LOS_LEAD
		# The target's own body sits on the terrain layer. It is not cover:
		# the ray is the gap between the ring and that body.
		var exclude := []
		if target is CollisionObject2D:
			exclude.append(target.get_rid())
		if not AttackAim.clear_shot(space, ray_start, to, exclude):
			continue  # a blocked ray does not spend the cooldown
		if not _can_hit(target):
			continue
		_cooldown[id] = wait + float(stats["cooldown"])
		var arrow := Arrow.new(_next_arrow_id, centre, to, get_path_to(target))
		_next_arrow_id += 1
		arrow.target = target
		arrow.owner = owner
		arrow.damage = damage + int(stats["damage"])
		arrows.append(arrow)
		if Interaction.multiplayer_on(multiplayer):
			show_arrow.rpc(arrow.id, centre, to, arrow.target_path)
		queue_redraw()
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


func _can_hit(target: Node2D) -> bool:
	if target is Mob:
		return target.state != Mob.State.HURT and target.state != Mob.State.DYING
	var health := target.get_node_or_null("Health") as PlayerHealth
	return health != null and not health.is_dead() and not health.is_invulnerable()


func _live_target(target: Node2D) -> bool:
	if not target.is_inside_tree() or target.is_queued_for_deletion():
		return false
	if target is Mob:
		return target.state != Mob.State.DYING
	return Mob.is_alive(target)


func _damage(target: Node2D, owner: int, damage: int) -> void:
	if target is Mob:
		target.take_hit(owner, damage)
	else:
		var health := target.get_node_or_null("Health") as PlayerHealth
		if health != null:
			health.take_damage(damage)


func _centre(cell: Vector2i) -> Vector2:
	return _map.to_global(_map.map_to_local(cell))


func _advance_arrows(delta: float, serving: bool) -> void:
	if arrows.is_empty():
		return
	for i in range(arrows.size() - 1, -1, -1):
		var arrow := arrows[i]
		if not arrow.in_flight():
			arrow.impact_age += delta
			if arrow.impact_age >= IMPACT_TIME:
				arrows.remove_at(i)
			continue
		var target := arrow.target
		if not serving and not arrow.target_path.is_empty():
			target = get_node_or_null(arrow.target_path) as Node2D
		var target_alive := is_instance_valid(target) and _live_target(target)
		if target_alive:
			arrow.to = target.global_position
		var arrived := arrow.advance(delta)
		if serving and arrived:
			arrow.impact_age = 0.0
			if Interaction.multiplayer_on(multiplayer):
				show_impact.rpc(arrow.id, arrow.position)
			if target_alive:
				_damage(target, arrow.owner, arrow.damage)
		elif arrow.elapsed >= MAX_FLIGHT_TIME:
			arrows.remove_at(i)
	queue_redraw()


func sync_to_peer(peer_id: int) -> void:
	for arrow in arrows:
		show_arrow.rpc_id(
			peer_id,
			arrow.id,
			arrow.from,
			arrow.to,
			arrow.target_path,
			arrow.position,
			arrow.heading,
			arrow.elapsed,
			arrow.impact_age
		)


@rpc("authority", "call_remote", "reliable")
func show_arrow(
	id: int,
	from: Vector2,
	to: Vector2,
	target_path: NodePath,
	at := Vector2.INF,
	heading := Vector2.ZERO,
	age := 0.0,
	impact_age := -1.0
) -> void:
	var arrow := Arrow.new(id, from, to, target_path)
	if at != Vector2.INF:
		arrow.position = at
		arrow.heading = heading
		arrow.elapsed = age
		arrow.impact_age = impact_age
	arrows.append(arrow)
	queue_redraw()


@rpc("authority", "call_remote", "reliable")
func show_impact(id: int, at: Vector2) -> void:
	for arrow in arrows:
		if arrow.id == id:
			arrow.position = at
			arrow.impact_age = 0.0
			queue_redraw()
			return


func _draw() -> void:
	for arrow in arrows:
		var tip := to_local(arrow.position)
		if arrow.in_flight():
			var direction := tip.direction_to(to_local(arrow.position + arrow.heading))
			DefenseSurveyArt.draw_bolt(self, tip, direction)
		else:
			DefenseSurveyArt.draw_impact(self, tip, arrow.impact_age / IMPACT_TIME)
