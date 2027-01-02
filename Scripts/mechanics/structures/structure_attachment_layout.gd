extends RefCounted
## Match physical wall joins to the placement and pose of elevated art.


static func foundation_span(
	offset: Vector2i, step: Vector2i, stone: bool, gate: bool
) -> Array[Vector2]:
	var center := cell_center(offset)
	if step.x != 0 and step.y != 0:
		var footing := Vector2(14.0 if step.x < 0 else 34.0, 27.0 if step.y < 0 else 40.0)
		return [footing, diagonal_end(center, step, gate)]
	var edge := center + Vector2(step * 8)
	var footing := edge - Vector2(step * 8)
	var end := edge + Vector2(step * 2)
	if step.x != 0:
		footing.y = maxf(footing.y, 25.0)
	elif step.y < 0:
		footing.x = clampf(footing.x, 14.0, 34.0)
		footing.y = 27.0
	elif stone:
		end.y += 10.0
	if stone and gate:
		end = edge + Vector2(step * 3)
	return [footing, end]


static func production_layout(
	map: TileMap, top_left: Vector2i, mine: bool, turns: int
) -> Dictionary:
	var pose := Transform2D(
		FootprintOrientation.angle_rad(turns), MineCart.footprint_position(map, top_left, turns)
	)
	pose.origin -= pose.basis_xform(MineCart.FOOTPRINT_CENTER)
	var art_shift := Vector2.ZERO
	if not mine:
		art_shift = pose.affine_inverse() * map.map_to_local(top_left + Vector2i.ONE)
		art_shift -= SawmillAnim.FOOTPRINT_CENTER
	return {
		"pose": pose,
		"art_shift": art_shift,
		"mine": mine,
	}


static func join_cell(step: Vector2i, index: int, size: Vector2i) -> Vector2i:
	if step.x != 0:
		return Vector2i(0 if step.x < 0 else size.x - 1, index)
	return Vector2i(index, 0 if step.y < 0 else size.y - 1)


static func cell_center(offset: Vector2i) -> Vector2:
	return Vector2(offset * 16 + Vector2i(8, 8))


static func diagonal_end(center: Vector2, step: Vector2i, gate: bool) -> Vector2:
	return center + Vector2(step * (13 if gate else 16))
