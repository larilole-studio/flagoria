extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Sample drive: start a game, walk right for 30 frames, check the hero moved.
## launch: --seed 49
## Pass --seed 0 to exercise a random map.

const WALK_FRAMES := 30
const MIN_MOVED := 1.0


func run() -> void:
	if not await start_game():
		return
	print("VERIFY_MAP ", JSON.stringify(current_scene.world_params.to_dict()))
	var start := hero().position
	await snapshot("start")
	step("walk")
	await hold("ui_right", WALK_FRAMES)
	var moved := hero().position.distance_to(start)
	print("smoke: hero moved %.1f px" % moved)
	await snapshot("walked")
	done(moved >= MIN_MOVED)
