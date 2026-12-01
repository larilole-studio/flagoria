## fixture
extends "res://.cursor/skills/verify-flagoria/drives/command_soldiers.gd"
## launch: --seed 7

const ORDERS_BUTTON := "CanvasLayer1/SoldierOrderButton"

var _squad: Array[Soldier] = []


func run() -> void:
	if not await start_game():
		return
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.set_physics_process(false)
	mobs.clear_mobs()
	await hold("ui_down", 8)
	await hold("ui_right", 38)
	await hold("ui_up", 22)
	if not await wait_until(func() -> bool: return hero().velocity.is_zero_approx(), 3.0):
		done(false)
		return
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var layout := _layout(map, origin)
	if layout.is_empty():
		_fail("tactical orders: no walkable fixture")
		return
	var owner := get_multiplayer().get_unique_id()
	for index in 2:
		_squad.append(
			_spawn(requests, str(index), owner, map.to_global(map.map_to_local(layout[index])))
		)
	var field := layout[3]
	if not await _guard(map, field) or not await _regroup():
		_fail("tactical orders: Guard or Regroup did not complete")
		return
	done(await _attack(requests, map, field))


func _guard(map: TileMap, field: Vector2i) -> bool:
	step("guard a chosen position")
	if not await _order("guard", "guard-explanation"):
		return false
	var guard_at := map.to_global(map.map_to_local(field))
	await tap_cell(
		field, func() -> void: await wait_until(func() -> bool: return _all_order("guard"), 2.0)
	)
	if not await wait_until(func() -> bool: return _at_destinations("guard"), 6.0):
		return false
	if not _squad.any(func(unit: Soldier) -> bool: return unit.move_target == guard_at):
		return false
	await snapshot("guard-position")

	return true


func _regroup() -> bool:
	step("regroup around the player")
	if not await _order("regroup", "regroup-explanation") or not _all_order("regroup"):
		return false
	var first := _squad[0].move_target
	var second := _squad[1].move_target
	if (
		first == second
		or first.distance_to(hero().position) > 24.0
		or second.distance_to(hero().position) > 24.0
	):
		return false
	if not await wait_until(func() -> bool: return _at_destinations("hold"), 6.0):
		return false
	await snapshot("regrouped")
	return true


func _attack(requests: SoldierRequests, map: TileMap, field: Vector2i) -> bool:
	step("focus on an enemy")
	if not await _order("attack", "attack-explanation"):
		return false
	var enemy := _spawn(requests, "target", 2, map.to_global(map.map_to_local(field)))
	var hp := enemy.hp
	await tap_cell(
		field, func() -> void: await wait_until(func() -> bool: return _all_order("attack"), 2.0)
	)
	var mode: SoldierMoveMode = current_scene.get_node(SoldierMoveMode.NODE_NAME)
	if mode.active or not _all_order("attack"):
		return false
	await snapshot("attack-target")
	return await wait_until(
		func() -> bool: return not is_instance_valid(enemy) or enemy.hp < hp, 6.0
	)


func _order(order: String, shot: String) -> bool:
	if not await wait_until(
		func() -> bool: return current_scene.get_node(ORDERS_BUTTON).visible, 3.0
	):
		return false
	await click(ORDERS_BUTTON)
	var radial: RadialMenu = current_scene.get_node(SoldierOrderRadial.RADIAL_PATH)
	var previous := _squad[0].order
	var index := SoldierOrderRadial.ORDERS.find(order)
	if index < 0 or not radial.visible:
		return false
	await _tap_radial(radial, index, 1)
	if not radial.visible or radial.highlighted != index or _squad[0].order != previous:
		return false
	await snapshot(shot)
	await _tap_radial(radial, index)
	return not radial.visible


func _spawn(requests: SoldierRequests, id: String, owner: int, at: Vector2) -> Soldier:
	return requests.spawn_saved(
		{"name": "orders_" + id, "owner": owner, "pos": at, "order": "hold", "hp": 20}
	)


func _all_order(order: String) -> bool:
	return _squad.all(func(unit: Soldier) -> bool: return unit.order == order)


func _at_destinations(order: String) -> bool:
	return (
		_all_order(order)
		and _squad.all(
			func(unit: Soldier) -> bool: return unit.position.distance_to(unit.move_target) < 1.0
		)
	)
