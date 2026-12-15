extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var overlay := current_scene.get_node("CanvasLayer1/BiomeOverlay") as Label
	if overlay.visible:
		done(false)
		return
	step("open the biome overlay")
	await tap_key(KEY_F3)
	var first := _player_cell(map)
	if not _shows_cell(overlay, first):
		done(false)
		return
	print("Biome overlay: ", overlay.text)
	await snapshot("biome-overlay-open")
	step("walk while the overlay is open")
	var movement := {
		Vector2i.RIGHT: "ui_right",
		Vector2i.LEFT: "ui_left",
		Vector2i.DOWN: "ui_down",
		Vector2i.UP: "ui_up"
	}
	for direction in movement:
		if map.predicted_clear(first + direction):
			await hold(movement[direction], 16)
			if first != _player_cell(map):
				break
	var current := _player_cell(map)
	var followed := first != current and _shows_cell(overlay, current)
	step("close the biome overlay")
	await tap_key(KEY_F3)
	done(followed and not overlay.visible)


func _player_cell(map: TileMap) -> Vector2i:
	return map.local_to_map(map.to_local(hero().global_position))


func _shows_cell(overlay: Label, cell: Vector2i) -> bool:
	return overlay.visible and "Tile %d, %d" % [cell.x, cell.y] in overlay.text
