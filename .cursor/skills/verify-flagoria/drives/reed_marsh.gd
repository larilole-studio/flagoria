extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Host beside a generated marsh bank.
## launch: --seed 99

const SkyIslands := preload("res://Scripts/world/sky_islands.gd")
const ReedMarsh := preload("res://Scripts/world/reed_marsh.gd")


func run() -> void:
	step("host a world beside a marsh bank")
	if not await start_game():
		return

	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var camera := hero().get_node("Camera2D") as Camera2D
	await snapshot("reed_marsh_edge")
	done(_marsh_at_bank(map) and camera.zoom.is_equal_approx(Vector2(0.7, 0.7)))


func _marsh_at_bank(map: TileMap) -> bool:
	var center := map.local_to_map(map.to_local(hero().global_position))
	for y in range(-5, 6):
		for x in range(-5, 6):
			var cell := center + Vector2i(x, y)
			if map.get_cell_source_id(SkyIslands.MARSH_LAYER, cell) != ReedMarsh.SOURCE_ID:
				continue
			var ground := map.get_cell_atlas_coords(0, cell)
			if ground != TileCatalog.SWAMP and ground != TileCatalog.SWAMP_SPECIAL:
				continue
			for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				var neighbor := map.get_cell_atlas_coords(0, cell + Vector2i(offset))
				if (
					neighbor
					in [
						TileCatalog.GRASS_A,
						TileCatalog.GRASS_B,
						TileCatalog.GRASS_C,
						TileCatalog.GRASS_D
					]
				):
					return true
	return false
