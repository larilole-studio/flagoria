extends "res://.cursor/skills/verify-flagoria/drives/abandoned_citadels.gd"
## Walk into a seeded occupied citadel, fight its guards, and claim the castle.

const Sites := preload("res://Scripts/world/ruined_sites.gd")
const MAP_BUTTON := "CanvasLayer1/MapButton"
const PARCHMENT := "CanvasLayer1/ParchmentMap"


func run() -> void:
	DisplayServer.window_set_size(Vector2i(960, 540))
	root.get_node("MapGen").store_draft(Fixture.params(Fixture.OCCUPIED_SEED))
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var site := Fixture.nearest_citadel(map)
	if site.is_empty():
		_fail("occupied ruin drive: missing seeded citadel")
		return
	var castle: Vector2i = site.castle
	var id: int = map.structure_placement_at(castle).id
	var ruins = Sites.for_map(map)
	if not ruins.is_occupied(id) or ruins.living_defenders(id) == 0:
		_fail("occupied ruin drive: missing seeded garrison")
		return
	var viewpoint: Vector2i = site.gate + Vector2i.DOWN * 5
	if not await _approach(map, site, viewpoint):
		return
	if not await _conquer(map, site):
		return
	await snapshot("conquered-ruin")
	if not await Walk.follow(self, map, hero(), viewpoint):
		_fail("occupied ruin drive: could not step away from the conquered site")
		return
	done(await _map_evidence("conquered-ruin-map", castle))


func _approach(map: TileMap, site: Dictionary, viewpoint: Vector2i) -> bool:
	step("walk from home to the occupied perimeter")
	Input.action_press("run")
	var arrived := await Walk.follow(self, map, hero(), viewpoint)
	Input.action_release("run")
	if not arrived:
		return _fail("occupied ruin drive: could not reach the perimeter")
	return await _map_evidence("occupied-ruin-map", site.castle) and await _enter(map, site.gate)


func _conquer(map: TileMap, site: Dictionary) -> bool:
	var castle: Vector2i = site.castle
	step("approach the castle with the garrison alive")
	if not await Walk.follow(self, map, hero(), castle + Vector2i.DOWN):
		return _fail("occupied ruin drive: could not reach the castle flag")
	await snapshot("garrison-blocks-claim")
	step("use the sword to defeat the defending soldiers")
	if not await _clear_garrison(map, castle):
		return _fail("occupied ruin drive: the player did not defeat the garrison")
	return await _take(map, site)


func _map_evidence(label: String, castle: Vector2i) -> bool:
	await click(MAP_BUTTON)
	var parchment: ParchmentMap = current_scene.get_node(PARCHMENT)
	if not await wait_until(parchment.is_open, 2.0):
		return _fail("occupied ruin drive: map did not open")
	if not parchment.view_cells_rect().has_point(castle):
		return _fail("occupied ruin drive: castle marker is outside the visible map")
	await snapshot(label)
	await click(PARCHMENT + "/CloseButton")
	return true


func _clear_garrison(map: TileMap, castle: Vector2i) -> bool:
	var soldiers := current_scene.get_node("World/Soldiers")
	for _attempt in 32:
		var player := hero() as CharacterBody2D
		if not Mob.is_alive(player):
			return false
		var nearest: Soldier
		var distance := INF
		for soldier: Soldier in Fixture.living_defenders(soldiers, castle):
			var reach := player.global_position.distance_squared_to(soldier.global_position)
			if reach < distance:
				distance = reach
				nearest = soldier
		if nearest == null:
			return true
		if distance > 29.0 * 29.0:
			var target := map.local_to_map(map.to_local(nearest.global_position))
			await Walk.follow(self, map, player, target)
			if not is_instance_valid(nearest):
				continue
		var direction := player.global_position.direction_to(nearest.global_position)
		await _aim_sword(player.get_node("AttackAim"), direction)
		if not await wait_until(func() -> bool: return not player.isAttacking, 2.0):
			return false
	return false


func _aim_sword(aim: AttackAim, direction: Vector2) -> void:
	var center: Vector2 = root.get_final_transform() * aim.attack_button().aim_center()
	var target := center + direction * 80.0
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 4
		touch.pressed = pressed
		touch.position = center if pressed else target
		Input.parse_input_event(touch)
		await process_frame
		if pressed:
			var drag := InputEventScreenDrag.new()
			drag.index = touch.index
			drag.position = target
			drag.relative = target - center
			Input.parse_input_event(drag)
			await process_frame
