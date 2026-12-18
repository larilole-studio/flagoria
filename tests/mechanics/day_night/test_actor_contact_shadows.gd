extends "res://tests/helpers/test_helpers.gd"

const ACTORS: Array[PackedScene] = [
	preload("res://Scripts/player/character_body_2d.tscn"),
	preload("res://Mobs/soldier.tscn"),
	preload("res://Mobs/mob.tscn"),
]


func _test_actor_contact_shadows() -> int:
	print("-- test_actor_contact_shadows")
	var params := MapGenParams.new()
	DayNight.begin(params, 480.0)
	var actors := Node2D.new()
	root.add_child(actors)
	var expected_texture: Texture2D
	var failures := 0
	for scene in ACTORS:
		var actor := scene.instantiate() as Node2D
		actor.set_multiplayer_authority(2)
		actors.add_child(actor)
		var shadow := actor.get_node_or_null("ContactShadow") as Sprite2D
		if shadow == null or shadow.texture == null:
			printerr("FAIL missing contact oval under ", actor.name)
			failures += 1
			continue
		if expected_texture == null:
			expected_texture = shadow.texture
		if shadow.texture != expected_texture:
			printerr("FAIL contact oval texture is not shared under ", actor.name)
			failures += 1
		actor.z_index = 6  # CharacterWallDraw raises the actor when it grazes a wall.
		var sprite := actor.get_node("Sprite2D") as Sprite2D
		if shadow.z_as_relative or shadow.z_index != -2 or sprite.z_index != 0:
			printerr("FAIL contact oval must stay at ground depth under ", actor.name)
			failures += 1
		actor.position = Vector2(30, 40)
		if shadow.global_position != Vector2(30, 41):
			printerr("FAIL contact oval did not follow the feet of ", actor.name)
			failures += 1
		for row in [
			[480.0, true, 0.25], [390.0, true, 0.625], [180.0, true, 1.0], [480.0, false, 1.0]
		]:
			params.day_night_cycle = row[1]
			DayNight.begin(params, row[0])
			if shadow.self_modulate.a != row[2]:
				printerr("FAIL contact oval opacity under ", actor.name, " at ", row)
				failures += 1
		actor.free()
		if is_instance_valid(shadow):
			printerr("FAIL contact oval survived removal of its actor")
			failures += 1
		params.day_night_cycle = true
		DayNight.begin(params, 480.0)
	actors.free()
	DayNight.stop()
	if failures == 0:
		print("PASS test_actor_contact_shadows")
	return failures
