## fixture
## launch: --seed 11
## map: medium
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"

const WorldMap := preload("res://Scripts/world/TileMap.gd")
const RUNS := [
	[Vector2i(0, 1), Vector2i(3, 1)],
	[Vector2i(0, 2), Vector2i(0, 4)],
	[Vector2i(5, 3), Vector2i(9, 3)],
	[Vector2i(7, 0), Vector2i(7, 2)],
]


func run() -> void:
	if not await start_game():
		return
	var map: WorldMap = current_scene.get_node(WORLD_MAP)
	var camera := hero().get_node("Camera2D") as Camera2D
	var around := map.local_to_map(map.to_local(hero().global_position))
	var at := _sea_plot(map, around)
	if at == Vector2i.MAX:
		printerr("bridge_junctions: no clear sea beyond the spawn")
		done(false)
		return
	step("place an L and a T in open water")
	for run_cells: Array in RUNS:
		if not map.build_bridge(at + run_cells[0], at + run_cells[1]):
			printerr("bridge_junctions: could not place run ", run_cells)
			done(false)
			return
	var look := map.to_global(map.map_to_local(at + Vector2i(4, 2)))
	camera.offset = look - camera.global_position
	for frame in 30:
		await process_frame
	await snapshot("bridge-junctions")
	done(true)


func _sea_plot(map: WorldMap, around: Vector2i) -> Vector2i:
	var nearest := Vector2i.MAX
	var distance := INF
	for dy in range(-10, 11):
		for dx in range(-12, 6):
			var top_left := around + Vector2i(dx, dy)
			var weight := Vector2(dx + 4, dy + 2).length_squared()
			if weight >= distance:
				continue
			var clear := true
			for run_cells: Array in RUNS:
				var start: Vector2i = top_left + run_cells[0]
				var end: Vector2i = top_left + run_cells[1]
				var direction := (end - start).sign()
				for index in int(start.distance_to(end)) + 1:
					var cell := start + direction * index
					if not map.is_drawn(cell) or not map.is_open_sea(cell):
						clear = false
			if clear:
				distance = weight
				nearest = top_left
	return nearest
