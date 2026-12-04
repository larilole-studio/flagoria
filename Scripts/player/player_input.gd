extends RefCounted
## Reads movement controls and applies the walk, run and joystick speed rules.


static func keyboard_axis() -> Vector2:
	var x := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	var y := int(Input.is_action_pressed("ui_down")) - int(Input.is_action_pressed("ui_up"))
	return Vector2(x, y)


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
		player.velocity += (player.input * player.ACCEL * scale * delta)
		player.velocity = player.velocity.limit_length(max_speed)

	_move_with_building_exits(player, delta)


static func _move_with_building_exits(player: CharacterBody2D, delta: float) -> void:
	var map := player.get_node_or_null(^"../worldMap") as TileMap
	if map == null or not map.has_method("is_hero_exit"):
		player.move_and_slide()
		return
	var feet: CollisionShape2D = player.get("body_shape")
	var motion := player.velocity * delta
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
	var before := player.global_position
	player.move_and_slide()
	if not WorldCellQueries.valid_position(map, map.to_local(player.global_position)):
		player.global_position = before
		player.velocity = Vector2.ZERO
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
