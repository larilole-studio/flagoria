## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Stage a gate and starting points. The hero walks and orders the soldier using game input.

const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const WorldMap := preload("res://Scripts/world/TileMap.gd")

var _map: WorldMap
var _gate: Vector2i


func run() -> void:
	if not await start_game():
		return
	_map = current_scene.get_node(WORLD_MAP)
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	current_scene.get_node("World/TowerGuns").set_physics_process(false)
	_gate = _find_lane()
	if _gate == Vector2i.MAX:
		printerr("gate_passage: no clear lane")
		done(false)
		return
	if not await _reach_approach():
		done(false)
		return
	_stage_gate()
	step("walk the owning hero across the gate")
	await snapshot("owner-approaches")
	var passed := await Walk.walk(self, _map, hero(), _gate + Vector2i.UP)
	await snapshot("owner-through" if passed else "owner-blocked")
	if not passed or not await _mob_stops(mobs):
		done(false)
		return
	mobs.clear_mobs()
	done(await _command_soldier() and await _enemy_soldier_stops())


func _find_lane() -> Vector2i:
	var start: Vector2i = _map.spawn_point
	var offsets := [
		Vector2i.LEFT,
		Vector2i.RIGHT,
		Vector2i.ZERO,
		Vector2i(0, -1),
		Vector2i(0, -2),
		Vector2i(0, 1),
		Vector2i(0, 2),
	]
	for radius in range(5, 20):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var center := start + Vector2i(dx, dy)
				if not offsets.all(
					func(offset: Vector2i) -> bool: return _map.predicted_clear(center + offset)
				):
					continue
				var south := center + Vector2i.DOWN
				var north := center + Vector2i.UP
				var home := (
					MobCatalog.HOME_SAND
					if _map.predict_cell(south)[0] == TileCatalog.SAND
					else MobCatalog.HOME_GRASS
				)
				if (
					MobSpawner.is_home_cell(_map, south, home)
					and MobSpawner.is_home_cell(_map, center, home)
					and MobSpawner.is_home_cell(_map, north, home)
					and not Walk.route(_map, start, south, 1).is_empty()
				):
					return center
	return Vector2i.MAX


func _reach_approach() -> bool:
	var feet := hero().get_node("CollisionShape2D") as CollisionShape2D
	var start := _map.local_to_map(_map.to_local(feet.global_position))
	var path := Walk.route(_map, start, _gate + Vector2i.DOWN, 1)
	for cell in path:
		if not await Walk.walk(self, _map, hero(), cell):
			return false
	return not path.is_empty()


func _stage_gate() -> void:
	(
		_map
		. replace_wall_cells_from_host(
			[
				[_gate + Vector2i.LEFT, 1, false, 3],
				[_gate, 1, true, 3],
				[_gate + Vector2i.RIGHT, 1, false, 3],
			]
		)
	)


func _command_soldier() -> bool:
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	var start := _map.to_global(_map.map_to_local(_gate + Vector2i.DOWN))
	var soldier := requests.spawn_saved(
		{"name": "gate_guard", "owner": 1, "order": "hold", "pos": start, "seed": 11}
	)
	if soldier == null:
		return false
	var player = hero()
	var command: SoldierCommand = player.get_node("SoldierCommand")
	var aim: AttackAim = player.get_node("AttackAim")
	var wheel: ToolWheel = current_scene.get_node("CanvasLayer1/ToolWheel")
	step("select the soldier and command it through the gate")
	await tap_key(KEY_4)
	var ready := await wait_until(
		func() -> bool:
			var attack = aim.attack_button()
			return (
				player.command_armed()
				and aim.can_aim()
				and not HudLayoutVisual.blocks_hud_actions()
				and not wheel.is_open()
				and attack != null
				and attack.is_visible_in_tree()
				and attack.hits(attack.aim_center())
			),
		2.0
	)
	var attack = aim.attack_button()
	if ready:
		var at: Vector2 = root.get_final_transform() * attack.aim_center()
		for pressed in [true, false]:
			var touch := InputEventScreenTouch.new()
			touch.position = at
			touch.pressed = pressed
			Input.parse_input_event(touch)
			await process_frame
	if (
		not ready
		or not await wait_until(
			func() -> bool: return str(soldier.name) in command.selected_names, 2.0
		)
	):
		printerr(
			(
				"gate_passage: selection failed (ready=%s armed=%s aim=%s HUD blocked=%s wheel open=%s "
				+ (
					"Attack visible=%s owner=%d peer=%d distance=%.1f range=%.1f selected=%s)"
					% [
						ready,
						player.command_armed(),
						aim.can_aim(),
						HudLayoutVisual.blocks_hud_actions(),
						wheel.is_open(),
						attack != null and attack.is_visible_in_tree(),
						soldier.owner_peer,
						player.multiplayer.get_unique_id(),
						command.global_position.distance_to(soldier.global_position),
						Tuning.value(&"command.select_max_px"),
						command.selected_names,
					]
				)
			)
		)
		return false
	var destination := _gate + Vector2i(0, -2)
	await tap_cell(destination)
	var goal := _map.to_global(_map.map_to_local(destination))
	if not await wait_until(
		func() -> bool: return soldier.global_position.distance_to(goal) < 2, 5.0
	):
		printerr("gate_passage: soldier stopped at ", soldier.global_position, ", goal ", goal)
		return false
	await snapshot("soldier-through")
	soldier.queue_free()
	await process_frame
	return true


func _mob_stops(mobs: MobSpawner) -> bool:
	var start := _map.to_global(_map.map_to_local(_gate + Vector2i.DOWN))
	var gate_y := _map.map_to_local(_gate).y
	var type := (
		MobCatalog.CRAB
		if _map.predict_cell(_gate + Vector2i.DOWN)[0] == TileCatalog.SAND
		else MobCatalog.SLIME
	)
	var spawner := mobs.get_node("MultiplayerSpawner") as MultiplayerSpawner
	var mob := spawner.spawn({"name": "gate_mob", "type": type, "pos": start, "seed": 11}) as Mob
	if mob == null:
		return false
	step("the chasing mob cannot enter the owner gate")
	var moved := await wait_until(
		func() -> bool: return is_instance_valid(mob) and mob.position.y <= gate_y + 12.0, 4.0
	)
	var blocked := moved
	for _frame in 40:
		await physics_frame
		blocked = (blocked and is_instance_valid(mob) and _map.local_to_map(mob.position) != _gate)
	await snapshot("mob-blocked")
	return blocked


func _enemy_soldier_stops() -> bool:
	var starting_hp := _map.wall_hp(_gate)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	var start := _map.to_global(_map.map_to_local(_gate + Vector2i.DOWN))
	var soldier := requests.spawn_saved(
		{"name": "gate_rival", "owner": 2, "order": "hold", "pos": start, "seed": 11}
	)
	if soldier == null:
		return false
	step("the enemy soldier strikes the gate without passing through")
	var attacked := await wait_until(
		func() -> bool: return _map.wall_hp(_gate) == starting_hp - 1, 4.0
	)
	var blocked := attacked and soldier.global_position.y > _map.map_to_local(_gate).y
	if not blocked:
		printerr(
			"gate_passage: gate HP ",
			starting_hp,
			" to ",
			_map.wall_hp(_gate),
			", soldier at ",
			soldier.global_position
		)
	await snapshot("enemy-soldier-blocked")
	return blocked
