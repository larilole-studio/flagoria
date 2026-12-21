class_name Soldier
extends Mob
## A trained unit that follows or holds, engaging nearby enemies on the host.

const UnitAppearance := preload("res://Scripts/player/unit_appearance.gd")
const SOLDIER_SCENE := "res://Mobs/soldier.tscn"
const BUILDING_REACH := 17.0
const SCAN_INTERVAL := 0.2
const RETURN_STOP := 1.0
const DETOUR_RADIUS := 8
const DETOUR_RETRY := 0.3
const CARDINAL_STEPS := [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT]
const FORMATION_BLUE := {
	1: preload("res://art/soldiers/soldier_sheet.png"),
	5: preload("res://art/soldiers/squad_5.png"),
	20: preload("res://art/soldiers/company_20.png"),
}
# Visible idle bounds relative to the formation origin, including the art offsets.
const STANDING_BODY_RECTS := {
	1: Rect2(-8, -14, 16, 15),
	SoldierFormations.SQUAD: Rect2(-13, -16, 26, 28),
	SoldierFormations.COMPANY: Rect2(-18, -30, 37, 40),
}
const ANIMATION_FPS := 8.0
const FACING_ROWS := [0, 2, 3, 1]

@export var owner_peer: int = 0:
	set(value):
		owner_peer = value
		if is_node_ready():
			sprite.get_node(UnitAppearance.BADGE_NAME).set_owner_peer(value)
@export var order: String = "follow"
@export var move_target := Vector2.ZERO
@export var barracks_anchor: Vector2i = Vector2i.ZERO

var member_anchors: Array[Vector2i] = []
var spawn_seed := 0

var _blocked_seconds := 0.0
var _detour: Array[Vector2] = []
var _detour_goal := Vector2.ZERO
var _detour_target := 0  # orders: zero, units: instance ID, buildings: negative placement ID
var _detour_retry_left := 0.0
var _hold_pos := Vector2.ZERO
var _strike_cd := 0.0
var _hurt_cd := 0.0
var _scan_cd := 0.0
var _engaged := false
var _attack_acquired := false
var _unit_target: Node2D
var _building_target := {}
var _displayed_strikes := 0
var _strike_started_ms := -10000


func setup_soldier(data: Dictionary) -> void:
	spawn_seed = int(data.get("seed", 0))
	setup(String(data.get("type", MobCatalog.SOLDIER)), data["pos"], spawn_seed)
	owner_peer = int(data.get("owner", 0))
	order = str(data.get("order", "follow"))
	move_target = data.get("move_target", Vector2.ZERO)
	member_anchors = read_members(data)
	barracks_anchor = member_anchors[0]
	if data.has("hp"):
		hp = int(data["hp"])
	_hold_pos = position


func setup_from_save(row: Dictionary) -> void:
	var pos_arr: Array = row.get("pos", [0.0, 0.0])
	var anchor_arr: Array = row.get("barracks_anchor", [0, 0])
	setup_soldier(
		{
			"type": MobCatalog.SOLDIER,
			"pos": Vector2(float(pos_arr[0]), float(pos_arr[1])),
			"seed": int(row.get("seed", 0)),
			"owner": int(row.get("owner", 0)),
			"order": str(row.get("order", "follow")),
			"barracks_anchor": Vector2i(int(anchor_arr[0]), int(anchor_arr[1])),
			"members": row.get("members", []),
			"hp": int(row.get("hp", MobCatalog.stat(MobCatalog.SOLDIER, "hp"))),
		}
	)


static func read_members(data: Dictionary) -> Array[Vector2i]:
	var members: Array[Vector2i] = []
	var source: Variant = data.get("members", [])
	if source is Array and source.size() in [SoldierFormations.SQUAD, SoldierFormations.COMPANY]:
		for anchor in source:
			if anchor is Vector2i or (anchor is Array and anchor.size() == 2):
				members.append(Vector2i(int(anchor[0]), int(anchor[1])))
		if members.size() == source.size():
			return members
	var anchor: Variant = data.get("barracks_anchor", Vector2i.ZERO)
	return [Vector2i(int(anchor[0]), int(anchor[1]))]


func member_count() -> int:
	return maxi(1, member_anchors.size())


func can_group() -> bool:
	return (
		is_owned_alive(owner_peer)
		and state == State.IDLE
		and order in ["follow", "hold"]
		and not _engaged
	)


func strike_damage() -> int:
	return ceili(float(member_count()) / SoldierFormations.SQUAD)


func _set_sprite_art() -> void:
	var count := member_count()
	var shadow_width: float = STANDING_BODY_RECTS[count].size.x / 16.0
	$ContactShadow.scale = Vector2(shadow_width, minf(shadow_width, 1.7))
	sprite.texture = FORMATION_BLUE[count]
	sprite.frame_coords = Vector2i.ZERO
	sprite.hframes = 9 if count == 1 else 3
	sprite.vframes = 4 if count == 1 else 1
	match count:
		SoldierFormations.SQUAD:
			sprite.position.y = -2
		SoldierFormations.COMPANY:
			sprite.position.y = -8
		_:
			sprite.position.y = -7
	_displayed_strikes = attacks
	UnitAppearance.for_soldier(sprite, owner_peer, _standing_body_rect().position.y)


func _standing_body_rect() -> Rect2:
	return STANDING_BODY_RECTS[member_count()]


func _set_sprite_frame() -> void:
	var now := Time.get_ticks_msec()
	if _displayed_strikes != attacks:
		_displayed_strikes = attacks
		_strike_started_ms = now
	var strike_frame := floori((now - _strike_started_ms) * ANIMATION_FPS / 1000.0)
	var frame := floori(anim_time * ANIMATION_FPS)
	var moving := state == State.WALK or state == State.CHASE
	if state == State.HURT or state == State.DYING:
		sprite.visible = frame % 2 == 0
	if member_count() > 1:
		var active := moving or strike_frame < 3
		sprite.frame = 1 + frame % 2 if active else 0
		return
	var column := frame % 2
	if moving:
		column = 2 + frame % 4
	elif strike_frame < 3:
		column = 6 + strike_frame
	sprite.frame_coords = Vector2i(column, FACING_ROWS[facing])


func think(delta: float) -> void:
	if _world == null:
		_world = get_node_or_null("../../worldMap") as TileMap
	_timer -= delta
	_strike_cd = maxf(0.0, _strike_cd - delta)
	_hurt_cd = maxf(0.0, _hurt_cd - delta)
	if state == State.DYING:
		if _timer <= 0.0:
			queue_free()
		return
	_check_swords()
	if state == State.DYING:
		return
	if state == State.HURT:
		if _timer <= 0.0:
			_start_idle()
		return
	_scan_cd -= delta
	if _scan_cd <= 0.0:
		_scan_cd = SCAN_INTERVAL
		_scan_targets()
	_engaged = order != "regroup" and _engage(delta)
	if not _engaged:
		if order == "attack":
			set_order("hold")
		_set_detour_target(0)
		_step_move(delta)


func take_hit(by_peer: int = 0, damage: int = 1) -> bool:
	if by_peer == owner_peer and owner_peer != 0:
		return false
	return super.take_hit(by_peer, damage)


func _step_move(delta: float) -> void:
	if order == "hold":
		_walk_toward(_hold_pos, delta, RETURN_STOP)
		return
	if order in ["move", "regroup"]:
		_step_command(delta)
		return
	if order == "guard":
		_walk_order(move_target, delta, 0.5)
		return
	var owner := get_node_or_null("../../" + str(owner_peer)) as Node2D
	if owner == null or not is_alive(owner):
		direction = Vector2.ZERO
		state = State.IDLE
		return
	_walk_order(owner.global_position, delta, SoldierStats.FOLLOW_STOP)
	_hold_pos = global_position


func _walk_toward(goal: Vector2, delta: float, stop: float) -> void:
	var offset := goal - global_position
	var distance := offset.length()
	if distance <= stop:
		direction = Vector2.ZERO
		state = State.IDLE
		return
	direction = offset / distance
	facing = MobCatalog.facing_for(offset)
	state = State.WALK
	var travel := minf(distance, Tuning.value(&"soldiers.walk_speed") * delta)
	var motion := direction * travel
	if not step(motion, false) and not step(Vector2(motion.x, 0), false):
		step(Vector2(0, motion.y), false)


func _set_detour_target(target_id: int) -> void:
	if _detour_target != target_id:
		_detour_target = target_id
		_detour.clear()
		_detour_retry_left = 0.0


func _walk_order(goal: Vector2, delta: float, stop: float, target_id: int = 0) -> bool:
	_set_detour_target(target_id)
	if global_position.distance_to(goal) <= stop:
		_detour.clear()
		_walk_toward(goal, delta, stop)
		return false
	_detour_retry_left = maxf(0.0, _detour_retry_left - delta)
	if not _detour.is_empty() and _detour_goal.distance_to(goal) > 16.0:
		_detour.clear()
	var before := global_position
	if not _detour.is_empty():
		var waypoint := _detour[0]
		_walk_toward(waypoint, delta, 0.0)
		if global_position.distance_to(waypoint) < 0.1:
			_detour.pop_front()
			return true
		if global_position.distance_squared_to(before) > 0.0001:
			return true
		_detour.clear()

	var to := goal - before
	_walk_toward(goal, delta, stop)
	if to.length() - global_position.distance_to(goal) > 0.001:
		return true
	if _detour_retry_left == 0.0:
		var travel := minf(to.length(), Tuning.value(&"soldiers.walk_speed") * delta)
		var at := before + to.normalized() * travel
		if _tree_blocks(at) if target_id == 0 else not can_stand_at(at):
			_detour_retry_left = DETOUR_RETRY
			_detour_goal = goal
			_find_detour(goal)
	return not _detour.is_empty()


func _tree_blocks(at: Vector2) -> bool:
	if _world == null:
		return false
	var half: Vector2 = MobCatalog.stat(mob_type, "body") * 0.5
	for corner in 4:
		var cell := _feet_cell(at, half, corner)
		if _world.has_tree(cell, true) and not _world.predicted_clear(cell):
			return true
	return false


func _find_detour(goal: Vector2) -> void:
	# Try a bounded grid around the blocked position. Each waypoint uses
	# the same feet clearance and the same movement step as a direct walk.
	var start := _world.local_to_map(_world.to_local(global_position))
	var target := _world.local_to_map(_world.to_local(goal))
	var frontier: Array[Vector2i] = [start]
	var came_from: Dictionary[Vector2i, Vector2i] = {start: start}
	var closest := start
	var best := global_position.distance_squared_to(goal)
	var cursor := 0
	while cursor < frontier.size():
		var cell := frontier[cursor]
		cursor += 1
		var distance := _cell_point(cell).distance_squared_to(goal)
		if distance < best:
			closest = cell
			best = distance
		if cell == target:
			break
		for step_dir: Vector2i in CARDINAL_STEPS:
			var next := cell + step_dir
			var offset := (next - start).abs()
			if maxi(offset.x, offset.y) > DETOUR_RADIUS or came_from.has(next):
				continue
			if can_stand_at(_cell_point(next)):
				came_from[next] = cell
				frontier.append(next)
	if closest == start:
		return
	while closest != start:
		_detour.append(_cell_point(closest))
		closest = came_from[closest]
	_detour.append(_cell_point(start))
	_detour.reverse()


func _cell_point(cell: Vector2i) -> Vector2:
	return _world.to_global(_world.map_to_local(cell))


func _step_command(delta: float) -> void:
	var to := move_target - global_position
	if to.length() <= 0.5:
		set_order("hold")
		state = State.IDLE
		return
	if _walk_order(move_target, delta, 0.0):
		_blocked_seconds = 0.0
	else:
		_blocked_seconds += delta
		if _blocked_seconds >= Tuning.value(&"command.blocked_seconds"):
			set_order("hold")
			state = State.IDLE


func _scan_targets() -> void:
	var world := get_node_or_null("../..")
	if world == null:
		return
	var sight := float(Tuning.value(&"soldiers.sight_range"))
	if order == "attack":
		if is_instance_valid(_unit_target):
			move_target = _unit_target.global_position
		elif not _attack_acquired:
			_set_targets(
				SoldierTarget.at_point(
					world, move_target, owner_peer, SoldierFormations.ATTACK_PICK_RADIUS
				)
			)
			_attack_acquired = true
		return
	var origin := move_target if order == "guard" else global_position
	_set_targets(SoldierTarget.at_point(world, origin, owner_peer, sight))


func _set_targets(target: Dictionary) -> void:
	_unit_target = target.get("unit")
	_building_target = target.get("building", {})


func _engage(delta: float) -> bool:
	if not _building_target.is_empty():
		return _engage_building(delta)
	if not is_instance_valid(_unit_target) or _unit_target.is_queued_for_deletion():
		return false
	var mob := _unit_target as Mob
	if (mob != null and mob.state == State.DYING) or (mob == null and not is_alive(_unit_target)):
		return false
	var target_position := _unit_target.global_position
	var origin := move_target if order == "guard" else global_position
	if (
		order != "attack"
		and origin.distance_to(target_position) > Tuning.value(&"soldiers.sight_range")
	):
		return false
	var target_box := mob.contact_box() if mob != null else player_box(_unit_target)
	if not contact_box().intersects(target_box):
		if mob is Soldier:
			_detour.clear()
			_walk_toward(target_position, delta, 0.0)
		else:
			_walk_order(target_position, delta, 0.0, _unit_target.get_instance_id())
		return true
	_detour.clear()
	_face_target(target_position)
	if _strike_cd <= 0.0 and _hit_unit(mob):
		_mark_strike()
	if mob != null and not mob is Soldier and mob.state != State.DYING and _hurt_cd <= 0.0:
		if take_hit():
			_hurt_cd = SoldierStats.HIT_EVERY
	return true


func _hit_unit(mob: Mob) -> bool:
	if mob != null:
		return mob.take_hit(owner_peer, strike_damage())
	var health := _unit_target.get_node_or_null("Health") as PlayerHealth
	return health != null and health.take_damage(strike_damage())


func _engage_building(delta: float) -> bool:
	var health := get_node_or_null("../../BuildingHealth") as BuildingHealth
	var id: int = _building_target["id"]
	if health == null or not health.is_hostile(id, owner_peer):
		_building_target = {}
		return false
	var target_position: Vector2 = _building_target["position"]
	if global_position.distance_to(target_position) > BUILDING_REACH:
		_walk_order(target_position, delta, BUILDING_REACH, -id)
		return true
	_detour.clear()
	_face_target(target_position)
	if _strike_cd <= 0.0 and health.host_damage(id, strike_damage(), owner_peer):
		_mark_strike()
	return true


func _mark_strike() -> void:
	_strike_cd = SoldierStats.HIT_EVERY
	attacks += 1


func _face_target(at: Vector2) -> void:
	var offset := at - global_position
	if not offset.is_zero_approx():
		facing = MobCatalog.facing_for(offset)
	direction = Vector2.ZERO
	state = State.IDLE


func is_owned_alive(peer_id: int) -> bool:
	return (
		owner_peer == peer_id and hp > 0 and state != State.DYING and not is_queued_for_deletion()
	)


func focus_attack(target: Dictionary) -> void:
	set_order("attack")
	_attack_acquired = true
	move_target = target["position"]
	_set_targets(target)


func move_to(destination: Vector2, next := "move") -> void:
	move_target = destination
	_blocked_seconds = 0.0
	set_order(next)


func set_order(next: String) -> void:
	order = next
	_attack_acquired = false
	_scan_cd = 0.0
	_set_targets({})
	_detour.clear()
	_detour_retry_left = 0.0
	if order == "hold":
		_hold_pos = global_position


func step(motion: Vector2, _leash: bool = true) -> bool:
	var to := global_position + motion
	if motion == Vector2.ZERO:
		return false
	if not can_stand_at(to):
		_strike_gate_in_path(to)
		return false
	global_position = to
	return true


func can_stand_at(pos: Vector2) -> bool:
	if _world == null:
		return false
	var half: Vector2 = MobCatalog.stat(mob_type, "body") * 0.5
	for corner in 4:
		var cell := _feet_cell(pos, half, corner)
		if _world.is_owned_gate(cell, owner_peer):
			continue
		if not _world.predicted_clear(cell) or _world.has_wall(cell):
			return false
	return true


func _strike_gate_in_path(to: Vector2) -> void:
	if _world == null or _strike_cd > 0.0 or not multiplayer.is_server():
		return
	var requests := get_node_or_null("../../StructureRequests") as StructureRequests
	if requests == null:
		return
	var half: Vector2 = MobCatalog.stat(mob_type, "body") * 0.5
	for corner in 4:
		var cell := _feet_cell(to, half, corner)
		var entry: Dictionary = _world.wall_state(cell)
		if entry.get("gate", false) and entry["owner"] != owner_peer:
			if requests.host_damage_wall(cell):
				_mark_strike()
			return
