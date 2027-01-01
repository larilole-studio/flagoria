class_name MobProjectiles
extends Node2D

const SHOT_SCENE := preload("res://Mobs/spit_projectile.tscn")
const MAX_IDLE_SHOTS := 128

var _spawner: MultiplayerSpawner
var _shot_index := 0
var _idle: Array[MobSpitProjectile] = []


func _init() -> void:
	name = "Projectiles"
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "MultiplayerSpawner"
	_spawner.spawn_path = NodePath("..")
	_spawner.spawn_function = _make_shot
	add_child(_spawner)


func _exit_tree() -> void:
	for shot in _idle:
		shot.free()
	_idle.clear()


func fire(from: Vector2, aim: Vector2, damage := Mob.CONTACT_DAMAGE) -> void:
	if not multiplayer.is_server() or from.is_equal_approx(aim):
		return
	_shot_index += 1
	_spawner.spawn([_shot_index, to_local(from), from.direction_to(aim), damage])


func clear() -> void:
	for shot in get_children():
		if shot is MobSpitProjectile:
			remove_child(shot)
			shot.queue_free()


func _make_shot(data: Array) -> Node:
	var shot: MobSpitProjectile
	var host := multiplayer.is_server()
	if host and not _idle.is_empty():
		shot = _idle.pop_back()
		shot.set_physics_process(true)
	else:
		shot = SHOT_SCENE.instantiate()
		if host:
			shot.finished.connect(_despawn)
	shot.name = "spit_%d" % int(data[0])
	shot.position = data[1]
	shot.heading = data[2]
	shot.damage = data[3]
	return shot


func _despawn(shot: MobSpitProjectile) -> void:
	remove_child(shot)
	if _idle.size() < MAX_IDLE_SHOTS:
		shot.reset_for_pool()
		_idle.append(shot)
	else:
		shot.queue_free()
