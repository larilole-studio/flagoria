extends "res://.cursor/skills/verify-flagoria/drives/build_ballista.gd"
## launch: --seed 11
## Build a ballista through the picker and read its placed cloth texture.


func after_place(map: TileMap, anchor: Vector2i) -> bool:
	var plot: Dictionary = map.structure_placement_at(anchor)
	var top_left := anchor
	for cell: Vector2i in plot["cells"]:
		top_left = top_left.min(cell)
	var at := map.map_to_local(top_left) - Vector2(8, 24)
	for child in map.get_children():
		var body := child as Sprite2D
		if body == null or body.position != at:
			continue
		var badge := body.get_node_or_null("TeamClothBadge") as Sprite2D
		if badge == null or not badge.is_visible_in_tree():
			continue
		var image := badge.texture.get_image()
		if image.get_pixel(2, 2).to_rgba32() != 0x3b6fe0ff:
			printerr("team cloth: the host ballista badge is missing its blue ramp")
			return false
		await snapshot("ballista-team-cloth")
		return true
	printerr("team cloth: the placed ballista has no visible badge")
	return false
