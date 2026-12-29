extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Enter a seeded neutral citadel on foot and take its castle, towers and stone gate.

const Fixture := preload("res://tests/helpers/ruin_fixture.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")


func host_from_menu() -> void:
	await click(WORLDS_BUTTON)
	await _lower_mob_rate()
	await click(NEW_WORLD_BUTTON)


func run() -> void:
	DisplayServer.window_set_size(Vector2i(960, 540))
	root.get_node("MapGen").store_draft(Fixture.params(23))
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var site := Fixture.nearest_citadel(map)
	if site.is_empty():
		_fail("citadel drive: expected a neutral stone gate and two towers")
		return
	if not await _enter(map, site.gate):
		return
	if not await _take(map, site):
		return
	await snapshot("claimed-citadel")
	done(true)


func _enter(map: TileMap, gate: Vector2i) -> bool:
	step("find the neutral stone gate")
	Input.action_press("run")
	var arrived := await Walk.follow(self, map, hero(), gate + Vector2i.DOWN * 2)
	Input.action_release("run")
	if not arrived:
		return _fail("citadel drive: the player could not reach the neutral perimeter")
	await snapshot("neutral-citadel-gate")
	step("walk through the neutral entrance")
	if not await Walk.walk(self, map, hero(), gate + Vector2i.UP * 2):
		return _fail("citadel drive: the neutral perimeter gate blocked a player")
	await snapshot("inside-neutral-citadel")
	return true


func _take(map: TileMap, site: Dictionary) -> bool:
	step("claim the castle from the courtyard")
	var castle: Vector2i = site.castle
	if not await Walk.follow(self, map, hero(), castle + Vector2i.DOWN):
		return _fail("citadel drive: the player could not reach the castle flag")
	if not await wait_until(func() -> bool: return _owner(map, castle) == 1, 8.0):
		return _fail("citadel drive: the castle did not change owner")
	for tower: Vector2i in site.towers:
		if _owner(map, tower) != 1:
			return _fail("citadel drive: a surviving tower missed the first claim")
	for wall: Vector2i in site.walls:
		if map.wall_state(wall).get("owner") != 1 or map.wall_hp(wall) != WallBuilder.STONE_HP:
			return _fail("citadel drive: a surviving stone wall missed the first claim")
	if not map.wall_state(site.gate).get("gate", false):
		return _fail("citadel drive: the claim removed the perimeter gate")
	return true


func _owner(map: TileMap, cell: Vector2i) -> int:
	return int(map.structure_placement_at(cell).get("owner", 0))
