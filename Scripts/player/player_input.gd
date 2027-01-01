extends RefCounted
## Reads movement controls and applies the walk, run and joystick speed rules.

const CAP_ACCELERATION_RATE := 8.0


static func keyboard_axis() -> Vector2:
	return Vector2(
		(
			int(Input.is_action_pressed("ui_right") or Input.is_physical_key_pressed(KEY_D))
			- int(Input.is_action_pressed("ui_left") or Input.is_physical_key_pressed(KEY_A))
		),
		(
			int(Input.is_action_pressed("ui_down") or Input.is_physical_key_pressed(KEY_S))
			- int(Input.is_action_pressed("ui_up") or Input.is_physical_key_pressed(KEY_W))
		)
	)


static func joystick_axis(joystick) -> Vector2:
	## The touch joystick's direction while a finger holds it, read every
	## physics frame: the joystick only signals on touch and drag events, so a
	## finger held still sends nothing.
	if not is_instance_valid(joystick) or joystick.ongoing_drag == -1:
		return Vector2.ZERO
	return joystick.get_button_pos().normalized()


static func _speed_scale(player: Node) -> float:
	## Run button on this hero's HUD. Missing when a hero is built on its own,
	## which keeps the walk cap. Joystick direction is not part of this scale.
	var button := player.get_node_or_null(^"../../CanvasLayer1/RunButton")
	if button != null and button.has_method("speed_scale"):
		return float(button.speed_scale())
	return 1.0


static func move_player(player, delta) -> void:
	player.input = player.get_input_axis()
	var max_speed := int(Tuning.value(&"movement.keyboard_speed"))
	if player.input == Vector2.ZERO:
		player.input = player.get_joystick_axis()
		if player.input != Vector2.ZERO:
			max_speed = int(Tuning.value(&"movement.joystick_speed"))
	var scale := _speed_scale(player)
	max_speed *= scale

	if player.input == Vector2.ZERO:  # no input
		if player.velocity.length() > (player.FRICTION * delta):
			# if we are moving we will slow down
			player.velocity -= player.velocity.normalized() * (player.FRICTION * delta)
		else:
			player.velocity = Vector2.ZERO
	else:  # moving the player
		var target_velocity: Vector2 = player.input * max_speed
		var capped_velocity: Vector2 = player.velocity.limit_length(max_speed)
		player.velocity = capped_velocity.move_toward(
			target_velocity, CAP_ACCELERATION_RATE * max_speed * delta
		)

	_move_with_building_exits(player, delta)


static func _move_with_building_exits(player: CharacterBody2D, delta: float) -> void:
	var map := player.get_node_or_null(^"../worldMap") as TileMap
	if map == null or not map.has_method("is_hero_exit"):
		player.move_and_slide()
		return
	if map.get_meta(&"join_input_pending", false):
		player.velocity = Vector2.ZERO
		return
	var feet: CollisionShape2D = player.get("body_shape")
	var motion := player.velocity * delta
	var join_area: Rect2i = map.get_meta(&"join_spawn_area", Rect2i())
	if join_area.has_area():
		var origin := map.local_to_map(map.to_local(player.global_position))
		var target := map.local_to_map(map.to_local(player.global_position + motion))
		if join_area.has_point(origin) and not join_area.has_point(target):
			player.velocity = Vector2.ZERO
			return
	var bounds := feet.global_transform * feet.shape.get_rect()
	var sweep := bounds.merge(Rect2(bounds.position + motion, bounds.size)).grow(player.safe_margin)
	var peer_id := player.get_multiplayer_authority()
	var ignored: Array[RID] = []
	var body := player.get_rid()
	if _hero_exit_in_bounds(map, sweep, peer_id):
		var shape := RectangleShape2D.new()
		shape.size = sweep.size
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = shape
		query.transform = Transform2D(0.0, sweep.get_center())
		query.collision_mask = player.collision_mask
		query.exclude = [body]
		for hit in player.get_world_2d().direct_space_state.intersect_shape(query):
			var obstacle: RID = hit["rid"]
			if hit["collider"] != map or map.get_layer_for_body_rid(obstacle) != 1:
				continue
			if map.is_hero_exit(map.get_coords_for_body_rid(obstacle), peer_id):
				PhysicsServer2D.body_add_collision_exception(body, obstacle)
				ignored.append(obstacle)
	player.move_and_slide()
	for obstacle in ignored:
		PhysicsServer2D.body_remove_collision_exception(body, obstacle)


static func _hero_exit_in_bounds(map: TileMap, sweep: Rect2, peer_id: int) -> bool:
	## Skip the collision query during ordinary walking away from marked exits.
	var bounds := map.global_transform.affine_inverse() * sweep
	var first := map.local_to_map(bounds.position)
	var last := map.local_to_map(bounds.end)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if map.is_hero_exit(Vector2i(x, y), peer_id):
				return true
	return false


static func walk_direction(velocity: Vector2) -> String:
	## The walk animation's facing for the owner's current velocity.
	if velocity.x < 0:
		return "Left"
	if velocity.x > 0:
		return "Right"
	if velocity.y < 0:
		return "Up"
	return "Down"
