extends RefCounted
## Sets up local camera zoom and checks which overlays cover play.

const MapZoom := preload("res://Scripts/player/map_zoom.gd")


static func attach_zoom(camera: Camera2D) -> void:
	var map_zoom := MapZoom.new()  # local camera only; zoom is never synced
	map_zoom.name = "MapZoom"
	camera.add_child(map_zoom)


static func overlay_covers_play(tree: SceneTree) -> bool:
	## The full map and radial hold local movement and attacks.
	if tree.has_group(RadialMenu.INPUT_CAPTURE_GROUP):
		return true
	var node := tree.get_first_node_in_group(ParchmentMap.GROUP)
	return node != null and node.is_open()
