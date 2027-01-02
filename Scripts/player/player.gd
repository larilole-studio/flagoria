extends CharacterBody2D

signal websocket_pose_applied(sample_usec: int)

const MotionMetrics := preload("res://Scripts/net/websocket_motion_metrics.gd")
const PlayerCamera := preload("res://Scripts/player/player_camera.gd")
const PeerSend := preload("res://Scripts/net/peer_send.gd")
const PlayerCombat := preload("res://Scripts/player/player_combat.gd")
const PlayerHud := preload("res://Scripts/player/player_hud.gd")
const PlayerInput := preload("res://Scripts/player/player_input.gd")
const AttackAimScript := preload("res://Scripts/player/attack_aim.gd")
const CharacterWallDraw := preload("res://Scripts/world/character_wall_draw.gd")
const UnitAppearance := preload("res://Scripts/player/unit_appearance.gd")
const ARMOUR_PICKUP := preload("res://art/mobs/armour_pickup.png")
const CLOTH_DARK := Color("#8f3e56")
const CLOTH_BASE := Color("#e0394c")
# The walk frame is centered 8 px above the hero's feet.
const STANDING_BODY_RECT := Rect2(-8, -16, 16, 16)

const FRICTION = 2400
const WEBSOCKET_POSE_INTERVAL := 0.05

var input = Vector2.ZERO
var owner_warps := 0
var validate_remote_movement := false

var reported_position: Vector2:
	get:
		return position if is_multiplayer_authority() else _reported_position
	set(value):
		_reported_position = value
var reported_rotation: float:
	get:
		return rotation
	set(_value):
		pass

var _last_land_position := Vector2.INF
var _movement := RemoteMovement.new()
var _movement_pending := false
var _correct_after := 0
var _reported_position := Vector2.INF
var _warp_hold := Vector2.INF
var _warp_hold_until := 0
var _warp_version := 0
var _websocket_pose := false
var _stamp_websocket_pose := false
var _pose_elapsed := WEBSOCKET_POSE_INTERVAL
var _remote_chop_time := 0.0
var _remote_chop_direction := ""

@onready var camera = $Camera2D
@onready var joystick = get_node_or_null(^"/root/Flagoria/CanvasLayer1/player_joystick")  # none when the hero runs outside the game scene, as in tests
@onready var animations = $AnimationPlayer
@onready var weapon = $weapon
@onready var combat_sfx: CombatSfx = $CombatSfx
@onready var health: PlayerHealth = $Health
@onready var sprite: Sprite2D = $Sprite2D
@onready var chop_sprite: Sprite2D = $ChopSprite
@onready var contact_shadow: Sprite2D = $ContactShadow
@onready var sword: Area2D = $weapon/sword
@onready var sword_shape: CollisionShape2D = $weapon/sword/CollisionShape2D
@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var _badge := UnitAppearance.new()
@onready var _armour_trim := Sprite2D.new()

const INTERACTION_PATH := "/root/Flagoria/World/Interaction"
const SWORD_DAMAGE := 1  ## half-hearts per sword hit
const REGEN_AMOUNT := 1  ## half-hearts per regen_timer tick
const BLINK_PERIOD_MS := 100  ## invulnerability blink: this long shown, this long faded
const CHOP_ROWS := {"Down": 0, "Left": 1, "Right": 2, "Up": 3}  ## rows of the chop sheet

const RESPAWN_HOLD_MS := 1000  ## longest a copy waits for its owner to catch up with a respawn

## On copies the owner moves: the respawn spot to hold while the owner's
## synced position is still the one from before it saw the respawn.
var _respawn_hold := Vector2.INF
var _respawn_hold_until := 0
## The owner's health.respawn_count when it sent an update, synced with
## its position. A copy holds the spawn until this reaches the number the
## server gave the respawn, so it needs no baseline of its own.
var owner_respawns := 0
## Physics frames left with the body's collision off after a respawn moved
## it. The physics server moves a body to a new position only at its next
## step, so for one tick the bodies of players who also just respawned still
## stand where they died. Colliding then pushes the owner off the server's
## spot, or (taking a body's top for a floor) carries it along when that
## body jumps to its own spot (found in a multi-peer play-test).
var _respawn_ghost_ticks := 0

var lastAnimDirection: String = "Down"
## The walk facing this player last sent with updateAnimation; the owner sends
## a new one only when the facing changes, not every physics frame.
var _sent_walk_direction := ""
## The walk facing the owner last sent; replayed when an attack ends.
var _walk_direction := "Down"
var isAttacking: bool = false
## How far the current swing turns from its four-way animation to the exact
## aim angle (#231), about AttackAim.ORIGIN; 0 for a four-way swing.
var swing_turn := 0.0


func _ready():
	# Only the owner moves in physics. Copies receive position from the
	# synchronizer during multiplayer polling.
	physics_interpolation_mode = (
		PHYSICS_INTERPOLATION_MODE_ON
		if is_multiplayer_authority()
		else PHYSICS_INTERPOLATION_MODE_OFF
	)
	_last_land_position = position
	if validate_remote_movement:
		_movement.reset(Time.get_ticks_usec(), _remote_speed_limit())
	reset_physics_interpolation()
	health.armour_gained.connect(_show_armour_pickup)
	health.damaged.connect(_on_damaged)
	health.healed.connect(_on_healed)
	health.died.connect(_on_died)
	health.respawned.connect(_on_respawned)
	health.health_changed.connect(_apply_dead_state.unbind(2))
	health.state_received.connect(_apply_dead_state.unbind(2))
	animations.mixer_applied.connect(_turn_swing)
	_websocket_pose = PeerSend.websocket(multiplayer.multiplayer_peer) != null
	_stamp_websocket_pose = OS.get_environment("FLAGORIA_BENCHMARK_POSE") == "1"
	var sync := get_node_or_null("MultiplayerSynchronizer") as MultiplayerSynchronizer
	if sync:
		sync.synchronized.connect(_on_synchronized)
		if _websocket_pose and is_multiplayer_authority():
			var config := sync.replication_config.duplicate() as SceneReplicationConfig
			for property in config.get_properties():
				config.property_set_replication_mode(
					property, SceneReplicationConfig.REPLICATION_MODE_NEVER
				)
			sync.replication_config = config
	_badge.name = "NameTag"
	_badge.position.y = STANDING_BODY_RECT.position.y - 11
	_badge.z_as_relative = false
	_badge.z_index = 1
	add_child(_badge)
	_badge.bind(get_multiplayer_authority(), [sprite, chop_sprite], CLOTH_DARK, CLOTH_BASE, true)
	_armour_trim.texture = ARMOUR_PICKUP
	_armour_trim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_armour_trim.position = Vector2(5, -7)
	_armour_trim.scale = Vector2(0.5, 0.5)
	_armour_trim.hide()
	add_child(_armour_trim)
	if not is_multiplayer_authority():
		return
	camera.make_current()
	# A peer that joins later gets the current walk facing on the next frame.
	multiplayer.peer_connected.connect(func(_id): _sent_walk_direction = "")
	PlayerCamera.attach_zoom(camera)
	var aim := AttackAimScript.new()  # local mouse aim; only the attack is sent
	aim.name = "AttackAim"
	add_child(aim)
	var command := SoldierCommand.new()
	command.name = "SoldierCommand"
	add_child(command)
	PlayerHud.bind(self, health)
	var interaction = get_node_or_null(INTERACTION_PATH)
	if interaction:
		interaction.bind(self)


func _process(delta):
	if not _remote_chop_direction.is_empty():
		_remote_chop_time += delta
		set_chop_pose(_remote_chop_direction, HarvestSync.pose_column(_remote_chop_time))
	# Hidden while dead; blinks while invulnerable after a hit or a respawn.
	sprite.visible = not health.is_dead() and not chop_sprite.visible
	var faded := health.is_invulnerable() and (Time.get_ticks_msec() / BLINK_PERIOD_MS) % 2 == 1
	sprite.modulate.a = 0.3 if faded else 1.0
	chop_sprite.modulate.a = sprite.modulate.a
	_armour_trim.visible = health.armour > 0
	_armour_trim.modulate.a = sprite.modulate.a
	_badge.modulate.a = 0.0 if health.is_dead() else sprite.modulate.a
	if _badge.visible:
		var tag_scale := Vector2.ONE / get_canvas_transform().get_scale()
		if _badge.scale != tag_scale:
			_badge.scale = tag_scale
	var map := get_node_or_null("/root/Flagoria/World/worldMap") as TileMap
	CharacterWallDraw.apply(self, map, STANDING_BODY_RECT)


func set_chop_pose(direction: String, col: int) -> void:
	## Interaction's chop (local only): show chop sheet column `col` facing
	## `direction` in place of the walk sprite, or the walk sprite again for -1.
	chop_sprite.visible = col >= 0 and not health.is_dead()
	if col >= 0:
		lastAnimDirection = direction
		chop_sprite.frame_coords = Vector2i(col, CHOP_ROWS[direction])
	sprite.visible = not health.is_dead() and not chop_sprite.visible


func set_remote_chop(direction: String) -> void:
	_remote_chop_direction = direction
	_remote_chop_time = 0.0
	set_chop_pose(direction, -1 if direction.is_empty() else 0)


func _physics_process(delta):
	if _respawn_ghost_ticks > 0:
		_respawn_ghost_ticks -= 1
		if _respawn_ghost_ticks == 0:
			_apply_dead_state()
	if not is_multiplayer_authority():
		if validate_remote_movement and _movement_pending:
			_accept_remote_movement()
		return
	if _websocket_pose:
		_pose_elapsed += delta
		if _pose_elapsed >= WEBSOCKET_POSE_INTERVAL:
			_pose_elapsed = fmod(_pose_elapsed, WEBSOCKET_POSE_INTERVAL)
			if _stamp_websocket_pose:
				_receive_websocket_pose.rpc(
					position,
					rotation,
					owner_respawns,
					owner_warps,
					MotionMetrics.POSE_STAMP_TAG | MotionMetrics.now_usec()
				)
			else:
				_receive_websocket_pose.rpc(position, rotation, owner_respawns, owner_warps)
	if health.is_dead():
		velocity = Vector2.ZERO
		return
	if PlayerCamera.overlay_covers_play(get_tree()):
		velocity = Vector2.ZERO
		return
	player_movement(delta)
	var direction := walk_direction()
	if direction != _sent_walk_direction:
		_sent_walk_direction = direction
		updateAnimation.rpc(direction)


func _unhandled_input(event):
	if not is_multiplayer_authority():
		return
	if health.is_dead():
		return
	if PlayerCamera.overlay_covers_play(get_tree()):
		return

	if not event.is_action_pressed("attack"):
		return
	if bomb_armed():
		var aim := get_node_or_null("AttackAim") as AttackAim
		if aim != null and aim.can_aim() and not aim.aiming:
			PlayerCombat.throw_bomb(self, null)
	else:
		attack_animation.rpc()


func bomb_armed() -> bool:
	return PlayerCombat.bomb_armed(self)


func attack_toward(direction: String, angle := NAN, bomb_reach: Variant = null):
	## Bomb reach is a world offset. A missing offset auto-targets from the hero.
	if bomb_armed():
		PlayerCombat.throw_bomb(self, bomb_reach)
	else:
		attack_animation.rpc(direction, angle)


@rpc("call_local")  # the call local calls in all remotes and the local too
func attack_animation(direction: String = "", angle: float = NAN):
	if (
		multiplayer.is_server()
		and multiplayer.get_remote_sender_id() > 1
		and (health.is_dead() or isAttacking)
	):
		return
	await PlayerCombat.swing(self, direction, angle)


func _turn_swing() -> void:
	PlayerCombat.turn_swing(weapon, animations, swing_turn)


func sword_active() -> bool:
	## True while this player's swing can hit: mid-attack and alive.
	return isAttacking and not health.is_dead()


func _enter_tree():
	set_multiplayer_authority(str(name).to_int())


func get_input_axis():
	input = PlayerInput.keyboard_axis()
	return input.normalized()


func get_joystick_axis() -> Vector2:
	return PlayerInput.joystick_axis(joystick)


func player_movement(delta):
	PlayerInput.move_player(self, delta)


func walk_direction() -> String:
	return PlayerInput.walk_direction(velocity)


@rpc("call_local")
func updateAnimation(direction: String):
	if direction not in AttackAimScript.DIRECTIONS:
		return
	_walk_direction = direction
	if isAttacking:
		return

	lastAnimDirection = direction
	animations.play("walk" + direction)


func spawn_position() -> Vector2:
	var main = get_node_or_null("/root/Flagoria")
	if main and main.has_method("_land_spawn_position"):
		return main._land_spawn_position(self, true)
	return position


func _show_armour_pickup() -> void:
	var pickup := Sprite2D.new()
	pickup.texture = ARMOUR_PICKUP
	pickup.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pickup.position = Vector2(0, -21)
	pickup.z_index = 1
	add_child(pickup)
	var rise := pickup.create_tween().set_parallel()
	rise.tween_property(pickup, "position:y", -37.0, 0.75)
	rise.tween_property(pickup, "modulate:a", 0.0, 0.25).set_delay(0.5)
	rise.chain().tween_callback(pickup.queue_free)


func _on_damaged(_amount: int):
	combat_sfx.play_event("hit")
	combat_sfx.play_event("hurt")


func _on_healed(_amount: int):
	# Regen only runs after damage, so this ticks only while recovering. Only
	# the peer that controls this player hears it.
	if is_multiplayer_authority():
		combat_sfx.play_event("regen")


func _on_died():
	combat_sfx.play_event("sting")


func _apply_dead_state():
	# Follows health state, however it arrived (a hit, set_health_now, a
	# respawn, or a late copy's state reply): a dead player neither blocks
	# movement nor hits until it respawns. The sprite hides in _process.
	var dead := health.is_dead()
	contact_shadow.visible = not dead
	body_shape.set_deferred("disabled", dead or _respawn_ghost_ticks > 0)
	if dead:
		weapon.visible = false
		sword_shape.set_deferred("disabled", true)


func _on_respawned(at: Vector2):
	if is_multiplayer_authority():
		owner_respawns = health.respawn_count
	else:
		_respawn_hold = at
		_respawn_hold_until = Time.get_ticks_msec() + RESPAWN_HOLD_MS
	position = at
	if validate_remote_movement:
		_movement_pending = false
		_movement.reset(Time.get_ticks_usec(), _remote_speed_limit())
	reset_physics_interpolation()
	velocity = Vector2.ZERO
	# On every peer: this body neither pushes nor is pushed until the
	# physics server has every respawned body at its new spot.
	_respawn_ghost_ticks = 1
	body_shape.set_deferred("disabled", true)


func apply_castle_warp(at: Vector2, version: int) -> void:
	if is_multiplayer_authority():
		owner_warps = version
	else:
		_warp_version = version
		_warp_hold = at
		_warp_hold_until = Time.get_ticks_msec() + RESPAWN_HOLD_MS
	_last_land_position = at
	_apply_land_position(at)
	if validate_remote_movement:
		_movement_pending = false
		_movement.reset(Time.get_ticks_usec(), _remote_speed_limit())


@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_websocket_pose(
	at: Vector2, facing: float, respawns: int, warps: int, stamp := 0
) -> void:
	if not _websocket_pose or not at.is_finite() or not is_finite(facing):
		return
	_reported_position = at
	rotation = facing
	owner_respawns = respawns
	owner_warps = warps
	_on_synchronized()
	if _stamp_websocket_pose and stamp > MotionMetrics.POSE_STAMP_TAG and position == at:
		websocket_pose_applied.emit(stamp ^ MotionMetrics.POSE_STAMP_TAG)


func _on_synchronized():
	if validate_remote_movement:
		_movement_pending = true
		return
	if _reported_position.is_finite():
		position = _reported_position
	# The owner keeps sending its pre-respawn position until the respawn
	# reaches it; keep the copy at the spawn until an update the owner sent
	# after it respawned (or the hold runs out), then follow again.
	if _respawn_hold != Vector2.INF:
		if owner_respawns >= health.respawn_count or Time.get_ticks_msec() > _respawn_hold_until:
			_respawn_hold = Vector2.INF
		else:
			position = _respawn_hold
	if _awaiting_warp():
		position = _warp_hold
	var map := get_node_or_null("../worldMap") as TileMap
	if map == null:
		return
	if WorldCellQueries.position_on_land(map, global_position):
		_last_land_position = position
		return
	var correction := _last_land_position
	if not WorldCellQueries.position_on_land(map, get_parent().to_global(correction)):
		correction = spawn_position()
	if not correction.is_finite():
		return
	_apply_land_position(correction)
	if multiplayer.is_server():
		_receive_land_correction.rpc_id(get_multiplayer_authority(), correction)


func _awaiting_warp() -> bool:
	if owner_warps >= _warp_version or Time.get_ticks_msec() > _warp_hold_until:
		_warp_hold = Vector2.INF
	return _warp_hold != Vector2.INF


static func _remote_speed_limit() -> float:
	return (
		RunControl.SPEED_SCALE
		* maxf(Tuning.value(&"movement.keyboard_speed"), Tuning.value(&"movement.joystick_speed"))
	)


func _accept_remote_movement() -> void:
	_movement_pending = false
	if health.is_dead() or owner_respawns != health.respawn_count or _awaiting_warp():
		return
	var map := get_node_or_null("../worldMap") as TileMap
	if map == null:
		return
	var now := Time.get_ticks_usec()
	var candidate: Vector2 = get_parent().to_global(_reported_position)
	var feet_offset := body_shape.global_position - global_position
	var path_ok := WorldCellQueries.hero_position_traversable.bind(
		map, get_multiplayer_authority(), feet_offset
	)
	if _movement.accepts(global_position, candidate, now, _remote_speed_limit(), path_ok):
		position = _reported_position
	elif now >= _correct_after:
		_correct_after = now + 250_000
		_receive_land_correction.rpc_id(get_multiplayer_authority(), position)


@rpc("any_peer", "call_remote", "reliable")
func _receive_land_correction(at: Vector2) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		_apply_land_position(at)


func _apply_land_position(at: Vector2) -> void:
	position = at
	velocity = Vector2.ZERO
	reset_physics_interpolation()


func _on_animation_player_animation_finished(anim_name):
	# An attack ended: back to the walk facing the owner last sent, which no
	# longer arrives every frame.
	lastAnimDirection = _walk_direction
	animations.play("walk" + _walk_direction)


func _on_regen_timer_timeout():
	health.heal(REGEN_AMOUNT)  # server only; full or dead players are skipped


func _on_hurt_box_area_entered(area):
	# An area never reports itself, and the hurtBox is on no layer anyway.
	var collision_player = area.get_parent().get_parent()
	if (
		collision_player.name != name
		and collision_player.has_method("sword_active")
		and collision_player.sword_active()
	):
		# A different player's sword, mid-swing. Every peer sees the overlap; only
		# the server's take_damage counts, and it syncs health and sounds to all.
		health.take_damage(SWORD_DAMAGE)
