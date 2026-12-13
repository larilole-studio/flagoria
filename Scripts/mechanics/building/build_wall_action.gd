class_name BuildWallAction
extends RefCounted
## The Wall tool's explicit action and current mode.

var _prompt := BuildPreview.new()


func setup(hud: CanvasLayer, action: Callable) -> void:
	_prompt.setup(hud, "WallPrompt", "WallAction", "Place", action)


func refresh(
	shown: bool, state: int, pending: bool, build: BuildPlacement, target: Vector2
) -> void:
	if not is_instance_valid(_prompt.popup):
		return
	_prompt.popup.visible = shown
	if not shown:
		return
	_prompt.action.text = ["Place", "Extend", "Position"][state]
	_prompt.action.disabled = (
		state == 0 and (pending or build.cell_ok.is_empty() or not build.cell_ok[0])
	)
	var details := BuildPreview.label_parts(build)
	var mode: String = (
		"Waiting for host"
		if pending
		else ["Position starter", "Starter placed", "Extend wall"][state]
	)
	if not details.is_empty():
		details.append("\n")
	details.append(mode)
	_prompt.present(
		"Wall", details, target, not build.reasons.is_empty() or not build.wall.refusal.is_empty()
	)
