## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"


func run() -> void:
	if not await start_game():
		return

	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var troops: SoldierRequests = current_scene.get_node("World/Soldiers")
	var sessions := current_scene.get_node("PlayerSessions")
	var clock := root.get_node("DayNight")
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	current_scene.get_node("World/TowerGuns").set_physics_process(false)

	step("stage a hero, soldier and rival squad with two owner appearances")
	sessions.place_starting_castle(2)
	await hold("ui_down", 24)
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var squad: Array[Vector2i] = []
	squad.resize(5)
	squad.fill(Vector2i.ZERO)
	var friendly := troops.spawn_saved(
		{
			"name": "friendly",
			"owner": 1,
			"order": "hold",
			"hp": 20,
			"pos": map.map_to_local(origin + Vector2i(-3, 0))
		}
	)
	var rival := troops.spawn_saved(
		{
			"name": "rival",
			"owner": 2,
			"order": "hold",
			"hp": 20,
			"members": squad,
			"pos": map.map_to_local(origin + Vector2i(2, 2))
		}
	)
	if friendly == null or rival == null:
		done(false)
		return

	friendly.set_physics_process(false)
	rival.set_physics_process(false)
	var custom := PlayerAppearance.custom_emblem(0x1051141051141)
	if (
		not sessions.set_appearance(1, "gold", "crown")
		or not sessions.set_appearance(2, "teal", custom)
	):
		done(false)
		return

	step("zoom in on both owners")
	for index in 8:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		Input.parse_input_event(wheel)
		await process_frame
	if not await wait_until(
		func() -> bool: return friendly.is_visible_in_tree() and rival.is_visible_in_tree(), 4.0
	):
		done(false)
		return

	step("capture unit appearance in day")
	clock.seek_phase("day")
	var day := str(clock.phase()) == "day"
	await snapshot("day")
	step("capture unit appearance in night")
	clock.seek_phase("night")
	var night := str(clock.phase()) == "night"
	await snapshot("night")
	done(day and night and friendly.is_visible_in_tree() and rival.is_visible_in_tree())
