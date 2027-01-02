extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49

const WALK_CAP := 130.0
const ACTIONS_BY_DIRECTION := {
	Vector2.RIGHT: "ui_right",
	Vector2.LEFT: "ui_left",
	Vector2.DOWN: "ui_down",
	Vector2.UP: "ui_up",
}


func run() -> void:
	if not await start_game():
		return
	var actor := hero() as CharacterBody2D
	await physics_frame
	var direction := Vector2.ZERO
	for candidate: Vector2 in ACTIONS_BY_DIRECTION:
		if not actor.test_move(actor.global_transform, candidate * 36.0):
			direction = candidate
			break
	if direction == Vector2.ZERO:
		_fail("movement response needs a clear lane near spawn")
		return

	var forward: String = ACTIONS_BY_DIRECTION[direction]
	var reverse: String = ACTIONS_BY_DIRECTION[-direction]
	step("walk from rest and check the first six ticks")
	Input.action_press(forward)
	for tick in 5:
		await physics_frame
	var fifth := actor.velocity.dot(direction)
	await physics_frame
	var sixth := actor.velocity.dot(direction)
	print("movement response: start measured %.3f and %.3f px/s at ticks 5 and 6" % [fifth, sixth])
	if fifth < 114.4 or not is_equal_approx(sixth, WALK_CAP):
		Input.action_release(forward)
		_fail("walk startup missed the speed target")
		return
	await snapshot("moving-forward")

	step("reverse from full speed and check when movement changes direction")
	await physics_frame
	Input.action_release(forward)
	Input.action_press(reverse)
	for tick in 6:
		await physics_frame
	var crossing := actor.velocity.dot(direction)
	for tick in 6:
		await physics_frame
	var reversed := actor.velocity.dot(direction)
	Input.action_release(reverse)
	print(
		(
			"movement response: reversal measured %.3f and %.3f px/s at ticks 6 and 12"
			% [crossing, reversed]
		)
	)
	if crossing > 0.0 or not is_equal_approx(reversed, -WALK_CAP):
		_fail("walk reversal missed the speed target")
		return
	await snapshot("moving-reversed")
	done(true)
