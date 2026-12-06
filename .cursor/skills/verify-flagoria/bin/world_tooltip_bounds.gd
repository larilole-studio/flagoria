extends RefCounted
## Call after the feature opens its tooltip, with visible actions including disabled ones.


static func check(tree: SceneTree, popup: WorldTooltip, expected_actions: int) -> bool:
	if not popup.is_visible_in_tree() or not popup.is_in_group(&"world_tooltips"):
		printerr("world tooltip: %s is missing or hidden" % popup.name)
		return false
	var viewport := popup.get_viewport_rect()
	var bubble := _viewport_rect(popup)
	var visible_actions := 0
	if not viewport.encloses(bubble):
		printerr("world tooltip: %s %s exceeds viewport %s" % [popup.name, bubble, viewport])
		return false
	for node in tree.get_nodes_in_group(&"world_tooltip_actions"):
		var action := node as BaseButton
		if not (popup.is_ancestor_of(action)) or not action.is_visible_in_tree():
			continue
		visible_actions += 1
		var rect := _viewport_rect(action)
		if not bubble.encloses(rect) or not viewport.encloses(rect):
			printerr(
				(
					"world tooltip: action %s %s exceeds bubble %s or viewport %s"
					% [action.name, rect, bubble, viewport]
				)
			)
			return false
	if visible_actions != expected_actions:
		printerr(
			(
				"world tooltip: %s expected %d registered visible actions, found %d"
				% [popup.name, expected_actions, visible_actions]
			)
		)
		return false
	return true


static func _viewport_rect(control: Control) -> Rect2:
	var transform := control.get_global_transform_with_canvas()
	var local := Rect2(Vector2.ZERO, control.size)
	return (transform * local).abs()
