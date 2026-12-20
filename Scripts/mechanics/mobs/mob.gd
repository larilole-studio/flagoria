class_name Mob
extends Node2D
## One mob. The server runs its behaviour; every other peer receives position,
## facing and state through the MultiplayerSynchronizer and only animates.
##
## Wander: pause, then walk toward a randomized destination on the type's home
## ground (grass or sand) within this mob's radius around its spawn point.
## Chase: head for the nearest player within CHASE_RADIUS, still on home
## ground, and give up once that player is past GIVE_UP_RADIUS or the mob is
## CHASE_LEASH from home.
## Contact: touching a living player costs it CONTACT_DAMAGE half-hearts
## (PlayerHealth's invulnerability spaces out repeat hits), then the mob
## stands still for the contact pause in MobCatalog.TIMING.
## Sword: a player's sword in the HurtBox while that player's sword_active()
## is true costs 1 HP, once per swing; a swing that reaches it during HURT is
## not used up and can still land after. A hit plays the hurt row (HURT); the
## last hit plays the hurt row, then the death puff (DYING), then the server
## frees the mob and the MultiplayerSpawner removes it everywhere.
## Kill points: the player whose hit kills the mob gets
## Points.MOB_KILL_POINTS for its type, once per mob id (no share for earlier
## hits). A second award message for that id adds nothing.
## Sounds: MobSfx (the Sfx child), driven by `state` and `attacks` changes.
## Raid: the host's RaidDirector sets a raid cell. Until it is cleared, this
## mob walks toward that cell without the home-ground leash, stops to damage a
## free-form wall in reach, and stays pinned so the ambient band keeps it. A
## player chase still wins until the calm that follows giving up.

enum State { IDLE, WALK, CHASE, HURT, DYING }

const CharacterWallDraw := preload("res://Scripts/world/character_wall_draw.gd")

const WANDER_RADIUS := 6 * 16  ## maximum px from home
const MIN_WANDER_RADIUS := 4 * 16
const WANDER_TARGET_ATTEMPTS := 8
const MIN_WANDER_TRAVEL := 8.0
const CHASE_RADIUS := 5 * 16  ## px: start chasing a player this close
const GIVE_UP_RADIUS := 8 * 16  ## px: stop once the target is this far
const CHASE_LEASH := 12 * 16  ## px from home: stop chasing past this
const CHASE_DETOUR_CELLS := 6
const CHASE_DETOUR_RETRY := 0.5
const CARDINAL_STEPS := [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT]
const CALM_TIME := 2.0  ## s after giving up before chasing again
const CONTACT_DAMAGE := 1  ## half-hearts per touch
const PLAYER_SCENE := "res://Scripts/player/character_body_2d.tscn"  ## its CollisionShape2D is the default player box
const HURT_TIME := 0.4  ## s of hurt row per hit: blink 0,1,0,1 at 10 fps
const PUFF_TIME := MobCatalog.PUFF_FRAMES / MobCatalog.PUFF_FPS
const IDLE_TIME := Vector2(1.0, 3.0)  ## seconds, min and max
## No raid assigned. Same sentinel as WallBuilder.NO_WALL.
const RAID_NONE := Vector2i(1 << 20, 0)
const RAID_REACH := 24.0  ## px: stand and hit a target-city wall this close
const RAID_HIT_INTERVAL := 1.0  ## s between host_damage_wall calls

@export var mob_type: String = MobCatalog.SLIME
@export var facing: int = MobCatalog.DOWN
@export var state: State = State.IDLE:
	set(value):
		var from := state
		if value != state:
			anim_time = 0.0
			if value != State.CHASE:
				_chase_detour.clear()
		state = value
		# Sounds follow the state on every peer, once it is in play: values
		# from the spawn packet arrive before the mob is ready.
		if value != from and is_node_ready():
			sfx.on_state_changed(from, value)
## Contact hits that landed. Counted by the server and synced on change, so
## every peer plays the attack sound once per hit.
@export var attacks := 0:
	set(value):
		var rose := value > attacks
		attacks = value
		if rose and is_node_ready():
			sfx.play_event("attack")
## Stay visible on uncharted ground (meant for final bosses; set from MobCatalog).
@export var visible_in_uncharted := false

var home := Vector2.ZERO
var wander_radius := float(WANDER_RADIUS)
var direction := Vector2.ZERO
var anim_time := 0.0
var rng := RandomNumberGenerator.new()
var target: Node2D
var attack_damage := CONTACT_DAMAGE
var chase_radius := float(CHASE_RADIUS)
var _timer := 0.0
var _wander_target := Vector2.INF
var _calm := 0.0
var _pause := 0.0
var hp := 1
var _chase_detour: Array[Vector2] = []
var _chase_detour_wait := 0.0
var _struck := {}  ## instance ids of attackers whose current swing already hit
var _world: TileMap
var _wall_body_rect: Rect2
var _chart_cell := Vector2i.MAX
var _raid_cell := RAID_NONE
var _raid_id := -1
var _raid_cool := 0.0
## Free-form cells passed to host_damage_wall, in order. A structure wall is
## never appended: the raid stops instead of striking it.
var _raid_strikes: Array[Vector2i] = []
static var _default_player_box := Rect2()  ## from PLAYER_SCENE, read once

@onready var sprite: Sprite2D = $Sprite2D
@onready var puff: Sprite2D = $Puff
@onready var hurt_box: Area2D = $HurtBox
@onready var sfx: MobSfx = $Sfx


func setup(type: String, at: Vector2, rng_seed: int) -> void:
	## Called by MobSpawner on every peer before the mob enters the tree.
	mob_type = type
	position = at
	home = at
	hp = MobCatalog.stat(type, "hp")
	visible_in_uncharted = MobCatalog.stats(type).get("visible_in_uncharted", false)
	rng.seed = rng_seed
	_timer = rng.randf_range(IDLE_TIME.x, IDLE_TIME.y)
	wander_radius = rng.randf_range(MIN_WANDER_RADIUS, WANDER_RADIUS)


func _ready() -> void:
	# Soldiers share this path. Only the server simulates movement in physics.
	physics_interpolation_mode = (
		PHYSICS_INTERPOLATION_MODE_ON if multiplayer.is_server() else PHYSICS_INTERPOLATION_MODE_OFF
	)
	reset_physics_interpolation()
	_set_sprite_art()
	_wall_body_rect = _standing_body_rect()
	puff.texture = load(MobCatalog.PUFF_SHEET)
	var shape := RectangleShape2D.new()
	shape.size = MobCatalog.stat(mob_type, "hurtbox")
	hurt_box.get_node("CollisionShape2D").shape = shape
	hurt_box.position.y = MobCatalog.HURTBOX_Y
	# Mobs live under World/Mobs, next to World/worldMap.
	_world = get_node_or_null("../../worldMap") as TileMap
	if _world and _world.has_signal("ground_changed"):
		_world.ground_changed.connect(_on_ground_changed)


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		think(delta)


func _process(delta: float) -> void:
	anim_time += delta
	if _world and _world.local_to_map(position) != _chart_cell:
		update_chart_visibility()
	var puffing := state == State.DYING and anim_time >= HURT_TIME
	sprite.visible = not puffing
	puff.visible = puffing
	$ContactShadow.visible = not puffing and mob_type != MobCatalog.TRADER
	if puffing:
		z_index = 0
		puff.frame = mini(
			int((anim_time - HURT_TIME) * MobCatalog.PUFF_FPS), MobCatalog.PUFF_FRAMES - 1
		)
	else:
		_set_sprite_frame()
		CharacterWallDraw.apply(self, _world, _wall_body_rect)


func _set_sprite_art() -> void:
	if mob_type == MobCatalog.TRADER:
		sprite.hframes = 1
		sprite.vframes = 1
		sprite.position.y = -11.0
	sprite.texture = MobCatalog.sheet(mob_type)


func _standing_body_rect() -> Rect2:
	# Visible bounds across the idle frames, relative to the feet.
	if mob_type == MobCatalog.SLIME:
		return Rect2(-7, -10, 14, 10)
	return Rect2(-8, -12, 16, 12)


func _set_sprite_frame() -> void:
	if mob_type != MobCatalog.TRADER:
		sprite.frame_coords = MobCatalog.frame(anim_name(), facing, anim_time)


func update_chart_visibility() -> void:
	## Local visuals only: hide this mob while the ground tile under it is not
	## generated on this peer (no layer-0 cell yet), show it once it is.
	## Runs when the mob enters a new tile and when the ground under it is
	## drawn or cleared (worldMap.ground_changed); nothing else changes it.
	if _world == null:
		return
	_chart_cell = _world.local_to_map(position)
	visible = visible_in_uncharted or _world.is_drawn(_chart_cell)


func _on_ground_changed(cells: Rect2i) -> void:
	if not cells.has_area() or cells.has_point(_world.local_to_map(position)):
		update_chart_visibility()


func anim_name() -> String:
	if state == State.HURT or state == State.DYING:
		return "hurt"
	return "idle" if state == State.IDLE else "walk"


func think(delta: float) -> void:
	## Server only: one behaviour step.
	if mob_type == MobCatalog.TRADER:
		return
	_timer -= delta
	_calm -= delta
	_pause -= delta
	_chase_detour_wait -= delta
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
	_touch_players()
	if _pause > 0.0:
		return
	if state == State.CHASE:
		_chase(delta)
		return
	var near := nearest_player(chase_radius) if _calm <= 0.0 else null
	if near:
		target = near
		state = State.CHASE
		_chase(delta)
	elif _has_raid() and _calm <= 0.0:
		_step_raid(delta)
	elif state == State.WALK:
		_step_wander(delta)
	elif _timer <= 0.0:
		_start_walk()


func pinned() -> bool:
	## Ambient despawn keeps a chasing mob, and a mob that still has a raid
	## cell, even past the despawn radius.
	return state == State.CHASE or _raid_cell != RAID_NONE


func assign_raid(cell: Vector2i, tower_id: int) -> void:
	## Host: walk toward `cell` (the target tower's flag) and strike that
	## city's free-form walls. A chase already in progress is left alone
	## until it goes calm; the cell stays set.
	_raid_cell = cell
	_raid_id = tower_id
	_raid_cool = 0.0


func clear_raid() -> void:
	_raid_cell = RAID_NONE
	_raid_id = -1
	_raid_cool = 0.0
	_raid_strikes.clear()


func players() -> Array:
	## Player bodies in this world (World holds players next to Mobs).
	var world_root := get_node_or_null("../..")
	if world_root == null:
		return []
	return world_root.get_children().filter(func(n: Node) -> bool: return n is CharacterBody2D)


func nearest_player(radius: float) -> Node2D:
	var best: Node2D = null
	var best_d := radius
	for p in players():
		if not is_alive(p):
			continue
		var d := position.distance_to(p.position)
		if d <= best_d:
			best = p
			best_d = d
	return best


static func is_alive(player: Node) -> bool:
	var health := player.get_node_or_null("Health") as PlayerHealth
	return health == null or not health.is_dead()


func take_hit(by_peer: int = 0, damage: int = 1) -> bool:
	## Server only: damage from player by_peer (0: unknown). Ignored
	## while already hurt or dying, so only the killing hit pays.
	if mob_type == MobCatalog.TRADER or state == State.HURT or state == State.DYING:
		return false
	hp -= damage
	direction = Vector2.ZERO
	if hp <= 0:
		state = State.DYING
		_timer = HURT_TIME + PUFF_TIME
		_award_kill(by_peer)
	else:
		state = State.HURT
		_timer = HURT_TIME
	return true


func _award_kill(by_peer: int) -> void:
	# Points sits at the main scene root, next to World (World/Mobs/<mob>).
	# The mob's name is its id for the life of this spawn (mob_0, ...).
	var points := get_node_or_null("../../../Points") as Points
	if points and by_peer > 0:
		points.award_kill(by_peer, str(name), int(Points.MOB_KILL_POINTS.get(mob_type, 0)))


static func swinging(attacker: Object) -> bool:
	## The player's sword_active() gate: mid-swing and alive.
	return attacker.has_method("sword_active") and attacker.sword_active()


func _sword_line_clear(attacker: Node2D) -> bool:
	## True when the terrain between the swing origin and this hurt box is
	## clear (AttackAim.clear_shot). Walls, water and plants that block
	## walking count as solid; an open gate's gap does not.
	var from: Vector2 = attacker.to_global(AttackAim.ORIGIN)
	var to: Vector2 = hurt_box.global_position
	var exclude: Array = []
	if attacker is CollisionObject2D:
		exclude.append(attacker.get_rid())
	return AttackAim.clear_shot(get_world_2d().direct_space_state, from, to, exclude)


func _check_swords() -> void:
	## A sword (player/weapon/sword) in the HurtBox counts while its player is
	## swinging, once per swing that lands.
	for id in _struck.keys():
		var attacker := instance_from_id(id)
		if not is_instance_valid(attacker) or not swinging(attacker):
			_struck.erase(id)
	for area in hurt_box.get_overlapping_areas():
		var attacker := area.get_parent().get_parent() if area.get_parent() else null
		if attacker == null or not swinging(attacker) or not is_alive(attacker):
			continue
		if _struck.has(attacker.get_instance_id()):
			continue
		if not _sword_line_clear(attacker):
			continue
		# A swing that lands during HURT is ignored, not used up: it can still
		# hit once the hurt window ends, if the swing lasts that long.
		if take_hit(str(attacker.name).to_int()):
			_struck[attacker.get_instance_id()] = true


func contact_box() -> Rect2:
	## The mob's body, standing on its feet at `position`.
	var size: Vector2 = MobCatalog.stat(mob_type, "body")
	return Rect2(position + Vector2(-size.x * 0.5, -size.y), size)


func _touch_players() -> void:
	var box := contact_box()
	for p in players():
		var health := p.get_node_or_null("Health") as PlayerHealth
		if health == null or health.is_dead():
			continue
		if box.intersects(player_box(p)) and health.take_damage(attack_damage):
			_pause = MobCatalog.TIMING.contact_pause
			attacks += 1


static func player_box(player: Node2D) -> Rect2:
	## The player's body collision box in world space: its own
	## CollisionShape2D, or PLAYER_SCENE's for a body without one.
	var local := _shape_box(player.get_node_or_null("CollisionShape2D"))
	if not local.has_area():
		if not _default_player_box.has_area():
			var scene_player: Node = load(PLAYER_SCENE).instantiate()
			_default_player_box = _shape_box(scene_player.get_node_or_null("CollisionShape2D"))
			scene_player.free()
		local = _default_player_box
	return Rect2(player.position + local.position, local.size)


static func _shape_box(node: Node) -> Rect2:
	var shape_node := node as CollisionShape2D
	if shape_node == null or not shape_node.shape is RectangleShape2D:
		return Rect2()
	var size: Vector2 = (shape_node.shape as RectangleShape2D).size
	return Rect2(shape_node.position - size * 0.5, size)


func _chase(delta: float) -> void:
	if (
		not is_instance_valid(target)
		or not is_alive(target)
		or position.distance_to(target.position) > GIVE_UP_RADIUS
		or position.distance_to(home) > CHASE_LEASH
	):
		target = null
		_calm = CALM_TIME
		_start_idle()
		return
	var to := target.position - position
	if to.length() < 1.0:
		return
	var travel := float(MobCatalog.stat(mob_type, "chase_speed")) * delta
	var motion := to.limit_length(travel)
	if _chase_detour.is_empty() and not step(motion, false):
		if _chase_detour_wait <= 0.0 and _world != null:
			_chase_detour_wait = CHASE_DETOUR_RETRY
			_chase_detour = _detour_to(target.global_position, CHASE_DETOUR_CELLS)
		if _chase_detour.is_empty():
			if not step(Vector2(motion.x, 0), false):
				step(Vector2(0, motion.y), false)
	elif _chase_detour.is_empty():
		facing = MobCatalog.facing_for(motion)
		return
	if not _chase_detour.is_empty():
		var offset := _chase_detour[0] - global_position
		motion = offset.limit_length(travel)
		if offset.length() <= 0.01 or step(motion, false):
			if offset.length() <= travel:
				_chase_detour.pop_front()
		else:
			_chase_detour.clear()
	facing = MobCatalog.facing_for(motion)


func _detour_to(goal: Vector2, radius: int) -> Array[Vector2]:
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
			if maxi(offset.x, offset.y) > radius or came_from.has(next):
				continue
			if can_stand_at(_cell_point(next)):
				came_from[next] = cell
				frontier.append(next)
	var route: Array[Vector2] = []
	if closest == start:
		return route
	while closest != start:
		route.append(_cell_point(closest))
		closest = came_from[closest]
	route.append(_cell_point(start))
	route.reverse()
	return route


func _cell_point(cell: Vector2i) -> Vector2:
	return _world.to_global(_world.map_to_local(cell))


func step(motion: Vector2, leash: bool = true) -> bool:
	## Move by `motion` if the feet stay on home ground; false when blocked.
	## With `leash`, a step outside the home area may only move closer.
	var to := position + motion
	if motion == Vector2.ZERO or not can_stand_at(to):
		return false
	if leash and to.distance_to(home) > maxf(wander_radius, position.distance_to(home)):
		return false
	position = to
	return true


func can_stand_at(pos: Vector2) -> bool:
	## Home ground under the whole feet box.
	if _world == null:
		return false
	var home_kind: int = MobCatalog.stat(mob_type, "home")
	var half: Vector2 = MobCatalog.stat(mob_type, "body") * 0.5
	for corner in 4:
		if not MobSpawner.is_home_cell(_world, _feet_cell(pos, half, corner), home_kind):
			return false
	return true


func add_feet_cells(into: Dictionary) -> void:
	## Set `into[cell] = true` for each map cell under the corners of the feet
	## box: the cells can_stand_at checks, so a plant growing on one of them
	## traps the mob. Writes into the caller's set, no array per call (#354).
	if _world == null:
		return
	var half: Vector2 = MobCatalog.stat(mob_type, "body") * 0.5
	for corner in 4:
		into[_feet_cell(position, half, corner)] = true


static func cells_under(mobs: Node) -> Dictionary:
	## The set (cell -> true) of cells under the feet of every Mob child of
	## `mobs` (World/Mobs), built once per regrowth pass (#354).
	var cells := {}
	if mobs != null:
		for node in mobs.get_children():
			if node is Mob:
				(node as Mob).add_feet_cells(cells)
	return cells


func _feet_cell(pos: Vector2, half: Vector2, corner: int) -> Vector2i:
	## The map cell under corner 0-3 of the feet box at `pos` (top left, top
	## right, bottom left, bottom right; the box's bottom edge is at pos.y).
	return _world.local_to_map(
		pos + Vector2(half.x if corner & 1 else -half.x, 0.0 if corner & 2 else -half.y)
	)


func _has_raid() -> bool:
	return _raid_cell != RAID_NONE


func _step_raid(delta: float) -> void:
	## Host only, from think. The walk and the strike live in RaidStep.
	_wander_target = Vector2.INF
	RaidStep.step(self, delta)


func _start_idle() -> void:
	_wander_target = Vector2.INF
	state = State.IDLE
	direction = Vector2.ZERO
	_timer = rng.randf_range(IDLE_TIME.x, IDLE_TIME.y)


func _start_walk() -> void:
	for _attempt in WANDER_TARGET_ATTEMPTS:
		# Square root keeps the samples uniform across the area of the disk.
		var radius := sqrt(rng.randf()) * wander_radius
		var goal := home + Vector2.from_angle(rng.randf() * TAU) * radius
		var offset := goal - position
		if offset.length() < MIN_WANDER_TRAVEL or not can_stand_at(goal):
			continue
		_wander_target = goal
		direction = offset.normalized()
		facing = MobCatalog.facing_for(direction)
		state = State.WALK
		return
	_start_idle()


func _step_wander(delta: float) -> void:
	if _wander_target == Vector2.INF:
		_start_idle()
		return
	var offset := _wander_target - position
	var distance := offset.length()
	var travel := float(MobCatalog.stat(mob_type, "wander_speed")) * delta
	if not step(offset.limit_length(travel)) or distance <= travel:
		_start_idle()
