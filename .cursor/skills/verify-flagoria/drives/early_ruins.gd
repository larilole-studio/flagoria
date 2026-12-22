extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Host a seeded island through Worlds, explore on foot, and take a neutral castle.

const Fixture := preload("res://tests/helpers/ruin_fixture.gd")
const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")


func host_from_menu() -> void:
	await click(WORLDS_BUTTON)
	await _lower_mob_rate()
	await click(HOST_BUTTON)


func run() -> void:
	# Configure the world draft before any gameplay input.
	root.get_node("MapGen").store_draft(Fixture.params())
	step("host the island and check the home castle")
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	if StartCastle.home_anchor(map, 1) != Fixture.HOME:
		_fail("ruin drive: expected the opening castle at its fixture anchor")
		return
	await snapshot("home-castle")
	var ruin := await _discover(map)
	if not ruin.is_empty() and await _claim(map, ruin):
		await snapshot("claimed-ruin")
		done(true)


func _discover(map: TileMap) -> Dictionary:
	var points := current_scene.get_node("Points")
	var land := current_scene.get_node("World/LandScore")
	step("walk to the neutral castle")
	Input.action_press("run")
	var arrived := await _walk_to(map, Fixture.OUTSIDE + Vector2i.DOWN * 2)
	Input.action_release("run")
	if not arrived:
		_fail("ruin drive: could not reach the neutral castle")
		return {}
	var ruin: Dictionary = map.structure_placement_at(Fixture.GATE)
	if (
		ruin.get("name") != "castle"
		or ruin.get("owner") != 0
		or ruin.get("start_castle", false)
		or land.covered_of(0) != 0
		or points.conquest_sites(1).has(WorldSave.cell_key(Fixture.GATE))
	):
		_fail("ruin drive: expected an unscored neutral castle separate from the home")
		return {}
	await snapshot("neutral-ruin")
	return ruin


func _claim(map: TileMap, ruin: Dictionary) -> bool:
	step("hold the ruin gate through the capture timer")
	if not await _walk_to(map, Fixture.OUTSIDE):
		return _fail("ruin drive: the gate approach was blocked")
	var capture := current_scene.get_node("World/TowerCapture") as TowerCapture
	if not await wait_until(func() -> bool: return capture.progress.has(ruin.id), 2.0):
		return _fail("ruin drive: approaching the gate did not start the capture")
	await snapshot("claiming-ruin")
	if not await wait_until(func() -> bool: return _owner(map) == 1, 8.0):
		return _fail("ruin drive: the player did not capture the neutral castle")
	var home: Dictionary = map.structure_placement_at(Fixture.HOME)
	var claimed: Dictionary = map.structure_placement_at(Fixture.GATE)
	var points := current_scene.get_node("Points")
	if (
		StartCastle.home_anchor(map, 1) != Fixture.HOME
		or home.get("owner") != 1
		or claimed.get("start_castle", false)
		or points.conquest_sites(1).count(WorldSave.cell_key(Fixture.GATE)) != 1
	):
		return _fail("ruin drive: capture changed the home or did not record one conquest")
	return true


func _owner(map: TileMap) -> int:
	return int(map.structure_placement_at(Fixture.GATE).get("owner", 0))


func _walk_to(map: TileMap, finish: Vector2i) -> bool:
	var player := hero() as CharacterBody2D
	var feet := player.get_node("CollisionShape2D") as Node2D
	var start := map.local_to_map(map.to_local(feet.global_position))
	var route := Walk.route(map, start, finish, 1)
	if route.is_empty():
		return false
	var i := 1
	while i < route.size():
		var direction := route[i] - route[i - 1]
		var last := i
		while (
			last + 1 < route.size() and last - i < 4 and route[last + 1] - route[last] == direction
		):
			last += 1
		if not await Walk.walk(self, map, player, route[last]):
			return false
		i = last + 1
	return true
