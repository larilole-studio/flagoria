class_name StructureTap
extends RefCounted

const PLACEMENT_ID := &"defense_placement_id"


static func placement_at(map: TileMap, world_position: Vector2) -> Dictionary:
	var point := map.to_local(world_position)
	var cell := map.local_to_map(point)
	var entry: Dictionary = map.structure_placement_at(cell)
	if not entry.is_empty() or map.has_wall(cell):
		return entry
	var selected := 0
	for node in map.get_children():
		if node is Sprite2D and node.has_meta(PLACEMENT_ID):
			if node.is_pixel_opaque(node.transform.affine_inverse() * point):
				selected = int(node.get_meta(PLACEMENT_ID))
	return map._structures.placement_details(selected)
