class_name MobProjectiles
extends Node2D

const SHOT_SCENE := "res://Mobs/spit_projectile.tscn"

var _spawner: MultiplayerSpawner
var _track_replication: Callable
var _shot_index := 0


func _init(track_replication: Callable) -> void:
	_track_replication = track_replication
	name = "Projectiles"
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "MultiplayerSpawner"
	_spawner.spawn_path = NodePath("..")
	_spawner.spawn_function = _make_shot
	add_child(_spawner)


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
	var shot: MobSpitProjectile = load(SHOT_SCENE).instantiate()
	shot.name = "spit_%d" % int(data[0])
	shot.position = data[1]
	shot.heading = data[2]
	shot.damage = data[3]
	_track_replication.call(shot)
	return shot
