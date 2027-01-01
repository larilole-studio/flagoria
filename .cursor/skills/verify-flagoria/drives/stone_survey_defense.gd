extends "res://.cursor/skills/verify-flagoria/drives/wave_defense.gd"
## launch: --seed 11
## Capture the shared range overlay on all peers. A fresh live shot after
## the late join checks what all connected peers render from the same RPC.


func run() -> void:
	step("start the Stone Survey match")
	await super.run()


func _before_camera(role: String) -> bool:
	var flags: Dictionary = _map._structures.towers()
	var own := get_multiplayer().get_unique_id()
	var land: LandScore = current_scene.get_node("World/LandScore")
	for id: int in flags:
		if flags[id].is_empty() or _map._structures.owner_of(id) != own:
			continue
		var flag: Vector2i = flags[id][0]
		await tap_key(KEY_1)
		await tap_cell(flag, func() -> void: await create_timer(0.55).timeout)
		if not await wait_until(func() -> bool: return land.selected_firing_range() == 48.0, 3.0):
			continue
		if role == "host":
			await snapshot("host-stone-ring")
		else:
			await snapshot(role + "-stone-ring")
		return true
	printerr("stone survey: ", role, " could not select an owned defense")
	return false


func _after_late_join(role: String) -> bool:
	if role == "host" and not _spawn_bolt_target():
		return false
	var caught := await wait_until(_arrow_visible, 8.0 if role != "client" else 105.0)
	if not caught:
		printerr("stone survey: ", role, " missed the new bolt")
		return false
	await snapshot(role + "-stone-bolt")
	if role == "host":
		return await wait_until(_peers_captured, 5.0)
	return write_marker(role + "-stone-bolt")


func _spawn_bolt_target() -> bool:
	var flag := _front + Vector2i.UP
	var at := _world_at(flag) + Vector2(_direction) * 44.0
	var mob := (
		_mobs.spawner.spawn(
			{"name": "bolt_target", "type": MobCatalog.SLIME, "pos": _mobs.to_local(at), "seed": 11}
		)
		as Mob
	)
	if mob == null:
		return false
	mob.hp = 1
	mob.assign_raid(flag, _tower_id(_front))
	return true


func _peers_captured() -> bool:
	return (
		FileAccess.file_exists(marker("client-stone-bolt"))
		and FileAccess.file_exists(marker("late-stone-bolt"))
	)
