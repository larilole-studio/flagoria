## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const LEVELS := [0, 5, 10]
const DAMAGE := [1, 6, 11]
const COOLDOWN := [1.50, 2.13, 1.68]
const TEAMS := ["blue", "red", "neutral", "mobs"]


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var center := map.local_to_map(map.to_local(hero().global_position)) + Vector2i(2, 0)
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.set_physics_process(false)
	for ambient: Mob in mobs.mobs():
		ambient.queue_free()
	var clock := root.get_node("DayNight")
	clock.set_process(false)
	clock.seek_phase("day")

	step("line up the wooden tower and both garrisons at levels 1, 6 and 11")
	var rows: Array = []
	var flags: Array[Vector2i] = []
	var ids: Array[int] = []
	for i in LEVELS.size():
		var anchor := center + Vector2i((i - 1) * 5, 3)
		rows.append([DefenseStats.WOOD, 1, anchor, 0, 0, false, 40, LEVELS[i]])
		flags.append(anchor + Vector2i.UP)
		for y in range(-5, 2):
			var lane := anchor + Vector2i(0, y)
			map.claim_ground(lane, TileCatalog.GRASS_A)
			if y <= -3:
				map.erase_cell(1, lane)
	if map.replace_structures(rows) != rows.size():
		done(false)
		return

	var camera := Camera2D.new()
	camera.zoom = Vector2(1.6, 1.6)
	current_scene.add_child(camera)
	camera.global_position = map.to_global(map.map_to_local(center)) - Vector2(0, 8)
	current_scene.get_node("CanvasLayer1").hide()
	current_scene.get_node("World/Traders").hide()
	camera.make_current()
	await snapshot("garrison-tiers")

	step("send one live raider into each tower's firing lane")
	root.get_node("GameSettings").set_raids_enabled(true, false)
	var guns: TowerGuns = current_scene.get_node("World/TowerGuns")
	var origins: Array[Vector2] = []
	var targets: Array[Mob] = []
	for i in flags.size():
		var from := map.to_global(map.map_to_local(flags[i]))
		origins.append(from)
		var mob := (
			(
				mobs
				. spawner
				. spawn(
					{
						"name": "garrison_raider_%d" % i,
						"type": MobCatalog.SLIME,
						"pos": mobs.to_local(from - Vector2(0, 64)),
						"seed": 11,
					}
				)
			)
			as Mob
		)
		if mob == null:
			done(false)
			return
		mob.hp = 100
		ids.append(map.structure_placement_at(flags[i])["id"])
		mob.assign_raid(flags[i], ids[i])
		targets.append(mob)
	var seen := {}
	if not await wait_until(_volley.bind(guns, origins, targets, ids, seen), 4.0):
		printerr("garrison: bolts verified for columns ", seen.keys())
		for i in flags.size():
			var id: int = map.structure_placement_at(flags[i])["id"]
			printerr(
				"garrison: column ",
				i,
				", HP ",
				targets[i].hp,
				", position ",
				targets[i].global_position,
				", reload ",
				guns.cooldown_remaining(id)
			)
		done(false)
		return
	await snapshot("garrison-volley")
	if not await wait_until(
		func() -> bool: return targets[0].hp < 100 and targets[1].hp < 100 and targets[2].hp < 100,
		4.0
	):
		printerr("garrison: a raider took no damage")
		done(false)
		return
	for mob in targets:
		mob.queue_free()

	done(await _show_owners(map, center))


func _show_owners(map: TileMap, center: Vector2i) -> bool:
	step("check heavy garrison owner banners on the same stone footprint")
	var rows: Array = []
	for i in TEAMS.size():
		var anchor := center + Vector2i(i * 4 - 6, 3)
		rows.append([DefenseStats.WOOD, [1, 2, 0, -1][i], anchor, 0, 0, false, 40, 14])
	if map.replace_structures(rows) != rows.size():
		return false
	var variants: Array[String] = []
	for child in map.get_children():
		if child is Sprite2D and child.has_node("LevelMarker"):
			variants.append(child.texture.resource_path.get_file())
	for team: String in TEAMS:
		if not variants.has("tower_garrison_3_%s.png" % team):
			printerr("garrison: missing owner art for ", team)
			return false
	await snapshot("garrison-owner-variants")
	return true


func _volley(
	guns: TowerGuns, origins: Array[Vector2], targets: Array[Mob], ids: Array[int], seen: Dictionary
) -> bool:
	for arrow in guns.arrows:
		var index := origins.find(arrow.from)
		if index >= 0 and arrow.target == targets[index] and arrow.damage == DAMAGE[index]:
			var reload := guns.cooldown_remaining(ids[index]) + arrow.elapsed
			if (
				arrow.in_flight()
				and arrow.elapsed >= 0.28
				and absf(reload - COOLDOWN[index]) < 0.05
			):
				seen[index] = true
	return seen.size() == origins.size()
