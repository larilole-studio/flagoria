class_name Spitter
extends Mob

const ATTACK_RANGE := 72.0
const STANDOFF := 40.0
const TINT := Color(0.76, 0.62, 1.0)
const GLOW := Color(1.0, 0.91, 0.57)

@export var spit_winding := false:
	set(value):
		spit_winding = value
		if is_node_ready():
			sprite.modulate = GLOW if value else TINT
			anim_time = 0.0
			queue_redraw()

var _wind_left := 0.0
var _cool_left := 0.0
var _aim_at := Vector2.ZERO


func _ready() -> void:
	super._ready()
	sprite.modulate = GLOW if spit_winding else TINT


func think(delta: float) -> void:
	_cool_left -= delta
	super.think(delta)


func take_hit(by_peer: int = 0, damage: int = 1) -> bool:
	if not super.take_hit(by_peer, damage):
		return false
	spit_winding = false
	return true


func anim_name() -> String:
	return "attack" if spit_winding else super.anim_name()


func _touch_players() -> void:
	pass


func _standing_body_rect() -> Rect2:
	return Rect2(-7, -10, 14, 10)


func _draw() -> void:
	if spit_winding:
		draw_rect(Rect2(-2, -16, 4, 4), Color("#593d58"))
		draw_rect(Rect2(-1, -15, 2, 2), GLOW)


func _chase(delta: float) -> void:
	target = nearest_player(GIVE_UP_RADIUS)
	if target == null or position.distance_to(home) > CHASE_LEASH:
		spit_winding = false
		super._chase(delta)
		return
	if spit_winding:
		_wind_left -= delta
		if _wind_left <= 0.0:
			spit_winding = false
			_cool_left = MobCatalog.TIMING.spitter_cooldown
			var shots := get_node_or_null("../Projectiles") as MobProjectiles
			if shots != null:
				shots.fire(to_global(Vector2(0, -6)), _aim_at, attack_damage)
				attacks += 1
		return
	var offset := target.position - position
	if offset.length() > ATTACK_RANGE:
		super._chase(delta)
	elif _cool_left <= 0.0:
		_aim_at = target.to_global(AttackAim.ORIGIN)
		facing = MobCatalog.facing_for(offset)
		_wind_left = MobCatalog.TIMING.spitter_windup
		spit_winding = true
	elif offset.length() < STANDOFF:
		var speed: float = MobCatalog.stat(mob_type, "chase_speed")
		var motion := -offset.normalized() * speed * delta
		if not step(motion, false) and not step(Vector2(motion.x, 0), false):
			step(Vector2(0, motion.y), false)
