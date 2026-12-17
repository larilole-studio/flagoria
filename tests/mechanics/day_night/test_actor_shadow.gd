extends "res://tests/helpers/test_helpers.gd"

const ACTOR_SCENES := [
	preload("res://Scripts/player/character_body_2d.tscn"),
	preload("res://Mobs/mob.tscn"),
	preload("res://Mobs/spitter.tscn"),
	preload("res://Mobs/soldier.tscn"),
]


func _test_actor_shadow() -> int:
	print("-- test_actor_shadow")
	var actors: Array[Node2D] = []
	var shadows: Array[Sprite2D] = []
	var failures := 0
	for scene: PackedScene in ACTOR_SCENES:
		var actor := scene.instantiate() as Node2D
		actors.append(actor)
		var shadow := actor.get_node_or_null("GroundShadow") as Sprite2D
		if shadow == null or shadow.z_as_relative or shadow.z_index != -1:
			printerr("FAIL actor has no shadow on the ground layer: ", scene.resource_path)
			failures += 1
			continue
		shadows.append(shadow)
	for sample: Array in [[180.0, 1.0], [390.0, 0.625], [480.0, 0.25]]:
		DayNight.begin(MapGenParams.new(), sample[0])
		for shadow: Sprite2D in shadows:
			var material := shadow.material as ShaderMaterial
			if material == null or material.get_shader_parameter("opacity") != sample[1]:
				printerr("FAIL actor shadow opacity at ", sample[0])
				failures += 1
			if material != shadows[0].material or shadow.texture != shadows[0].texture:
				printerr("FAIL actor shadow resources are duplicated")
				failures += 1
	DayNight.stop()
	for actor: Node2D in actors:
		actor.free()
	for shadow: Sprite2D in shadows:
		if is_instance_valid(shadow):
			printerr("FAIL an actor shadow survived its entity")
			failures += 1
	if failures == 0:
		print("PASS test_actor_shadow")
	return failures
