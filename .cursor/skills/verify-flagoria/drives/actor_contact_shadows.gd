## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const MOB_TYPES := [MobCatalog.SLIME, MobCatalog.CRAB, MobCatalog.PIGLET]
const MOB_OFFSETS := [Vector2(-37, 17), Vector2(29, 17), Vector2(0, 35)]
const MOB_SCENE := preload("res://Mobs/mob.tscn")


func run() -> void:
	if not await start_game():
		return
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	var troops: SoldierRequests = current_scene.get_node("World/Soldiers")
	current_scene.get_node("World/TowerGuns").set_physics_process(false)
	var player := hero()
	player.position += Vector2(-12, 64)
	player.reset_physics_interpolation()
	var camera := player.get_node("Camera2D") as Camera2D
	camera.zoom = Vector2(2.75, 2.75)
	camera.offset = Vector2(0, 12)
	camera.reset_smoothing()
	camera.force_update_scroll()
	for i in MOB_TYPES.size():
		var mob := MOB_SCENE.instantiate() as Mob
		mob.setup(MOB_TYPES[i], player.position + MOB_OFFSETS[i], i)
		mobs.add_child(mob)
		mob.set_physics_process(false)
	for i in 2:
		var soldier := (
			troops
			. spawn_saved(
				{
					"name": "shadow_soldier_%d" % i,
					"owner": i + 1,
					"order": "hold",
					"pos": player.position + Vector2(-23 if i == 0 else 23, -10),
					"members": [Vector2i.ZERO],
					"hp": 4,
				}
			)
		)
		if soldier == null:
			done(false)
			return
		soldier.set_physics_process(false)

	await process_frame
	await process_frame
	var clock := root.get_node("DayNight")
	step("actor contact ovals in daylight")
	clock.seek_phase("day")
	await snapshot("day")
	step("actor contact ovals at dusk")
	clock.seek_phase("dusk")
	await snapshot("dusk")
	step("actor contact ovals at night")
	clock.seek_phase("night")
	await snapshot("night")
	done(true)
