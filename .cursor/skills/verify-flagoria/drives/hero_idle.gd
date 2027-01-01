extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 49

const FACINGS := ["Down", "Left", "Right", "Up"]
const ACTIONS_BY_ROW := ["ui_down", "ui_left", "ui_right", "ui_up"]
const POSE := "hero-idle-pose"

var _port := OS.get_environment("FLAGORIA_IDLE_PORT").to_int()
var _sync_dir := OS.get_environment("FLAGORIA_IDLE_SYNC_DIR")


func run() -> void:
	if _port > 0 and not DirAccess.dir_exists_absolute(_sync_dir):
		_fail("set FLAGORIA_IDLE_SYNC_DIR to a fresh shared directory")
		return
	if OS.get_environment("FLAGORIA_IDLE_OBSERVER") == "1":
		if await _join_from_menu(_port):
			done(await _observe())
		return
	if await start_game(_port if _port > 0 else -1):
		done(await _exercise())


func _exercise() -> bool:
	var actor := hero() as CharacterBody2D
	for row in [2, 1, 0, 3]:
		step("walk %s and release" % FACINGS[row])
		await hold(ACTIONS_BY_ROW[row], 15)
		if not await wait_until(func() -> bool: return actor.velocity.length() <= 0.1, 2.0):
			return _fail("hero did not stop")
		if not await _holds_pose(actor, row):
			return false
		await snapshot("idle-" + FACINGS[row].to_lower())
		if _port > 0:
			DirAccess.make_dir_absolute(_sync_dir.path_join("%s-%d" % [POSE, row]))
			print("IDLE_POSE_READY ", FACINGS[row])
			if not await wait_until(func() -> bool: return _marked("seen", row), 45.0):
				return _fail("observer did not confirm " + FACINGS[row])
	step("attack from rest")
	if not await _swing_to_pose(actor, 3):
		return false
	step("walk, release and attack")
	await hold("ui_down", 15)
	if not await _swing_to_pose(actor, 0):
		return false
	step("restart the walk cycle")
	Input.action_press("ui_down")
	var walking := await _walk_advances(actor)
	if walking:
		await snapshot("walking-again")
		step("attack while continuing to walk")
		walking = await _finish_swing(actor, 0) and await _walk_advances(actor)
	Input.action_release("ui_down")
	return walking or _fail("walk cycle never advanced")


func _walk_advances(actor: Node2D) -> bool:
	return await wait_until(
		func() -> bool: return _frame(actor).x > 0 and _frame(actor).y == 0, 1.0
	)


func _swing_to_pose(actor: Node2D, row: int) -> bool:
	return await _finish_swing(actor, row) and await _holds_pose(actor, row)


func _finish_swing(actor: Node2D, row: int) -> bool:
	var animator := actor.get_node("AnimationPlayer") as AnimationPlayer
	var attack := StringName("attack" + FACINGS[row])
	var finished: Array[StringName] = []
	animator.animation_finished.connect(
		func(name: StringName) -> void: finished.append(name), CONNECT_ONE_SHOT
	)
	await tap("attack")
	if not await wait_until(func() -> bool: return animator.current_animation == attack, 1.0):
		return _fail("swing did not start: %s (%s)" % [attack, animator.current_animation])
	return (
		await wait_until(func() -> bool: return attack in finished, 2.0)
		or _fail("swing did not complete")
	)


func _observe() -> bool:
	var actor := current_scene.get_node("World/1") as Node2D
	for row in [2, 1, 0, 3]:
		step("observe held %s pose" % FACINGS[row])
		if not await wait_until(
			func() -> bool: return _marked(POSE, row) and _frame(actor) == Vector2i(0, row), 10.0
		):
			return _fail("observer did not receive the held " + FACINGS[row] + " pose")
		if not await _holds_pose(actor, row):
			return false
		DirAccess.make_dir_absolute(_sync_dir.path_join("seen-%d" % row))
	return true


func _marked(prefix: String, row: int) -> bool:
	return DirAccess.dir_exists_absolute(_sync_dir.path_join("%s-%d" % [prefix, row]))


func _holds_pose(actor: Node2D, row: int) -> bool:
	var expected := Vector2i(0, row)
	for tick in range(Engine.physics_ticks_per_second + 1):
		if _frame(actor) != expected:
			return _fail(
				(
					"%s idle tick %d showed %s, expected %s"
					% [FACINGS[row], tick, _frame(actor), expected]
				)
			)
		await physics_frame
	return true


func _frame(actor: Node2D) -> Vector2i:
	return (actor.get_node("Sprite2D") as Sprite2D).frame_coords
