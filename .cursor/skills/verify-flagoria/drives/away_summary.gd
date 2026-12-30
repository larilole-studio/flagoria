## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"


func run() -> void:
	if not await start_game():
		return
	root.size = Vector2i(960, 540)
	var panel := AwaySummaryPopup.new()
	current_scene.get_node("CanvasLayer1").add_child(panel)
	panel.show_report(
		{
			"collected": Vector2i(120, 80),
			"damage": [["sawmill", 3]],
			"lost": {"outpost": 1},
			"gained": {"city": 1}
		}
	)
	await process_frame
	await process_frame
	if not Rect2(Vector2.ZERO, panel.get_viewport_rect().size).encloses(panel.get_global_rect()):
		done(false)
		return
	await snapshot("return-summary")
	step("dismiss the report")
	var dismiss := panel.find_child("Dismiss", true, false) as Button
	await click(str(current_scene.get_path_to(dismiss)))
	var closed := await wait_until(func() -> bool: return not is_instance_valid(panel), 2.0)
	if closed:
		await snapshot("return-summary-dismissed")
	done(closed)
