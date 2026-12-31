extends "res://tests/helpers/dedicated_rejoin_fixture.gd"


func exercise() -> bool:
	if not await start_server("") or not await join_server(""):
		return fail_row("open server did not admit the player")
	if not await _open_rejoin() or not await _voluntary_leave():
		return false
	stop_server()
	return await _protected_rejoin()


func _open_rejoin() -> bool:
	var original_peer := peer_id()
	if not await wait_until(
		func() -> bool:
			return (
				appearance() == APPEARANCE
				and current_scene.get_node("PlayerSessions").is_admin(original_peer)
			),
		8.0
	):
		return fail_row("initial appearance or fixture grant did not arrive")
	await grant_resources()
	if not await wait_until(func() -> bool: return balance().x >= 3, 8.0):
		return fail_row("fixture resources did not arrive")
	var before := balance()
	var wall := _place_wall()
	if wall == Vector2i.MAX or not await _save_edit(wall, before):
		return fail_row(
			(
				"wall %s did not sync and save (host wall %s, balance %s -> %s)"
				% [wall, read_server().get("built_wall", []), before, balance()]
			)
		)

	var saved_balance := balance()
	if (
		not await disconnect_until_rejoin()
		or not await wait_until(func() -> bool: return players().is_empty(), 8.0)
	):
		return fail_row("dropped relay did not remove the old peer and offer Rejoin")
	await click(REJOIN)
	if not await wait_until(
		func() -> bool:
			return (
				match_visible()
				and peer_id() != original_peer
				and players().keys() == [str(peer_id())]
				and appearance() == APPEARANCE
				and current_scene.get_node(WORLD_MAP).has_wall(wall)
				and balance() == saved_balance
			),
		START_TIMEOUT_S
	):
		return fail_row("manual Rejoin did not restore one player, appearance, wall and balance")
	print("PASS manual Rejoin restored the edited session under a new peer ID")
	return true


func _place_wall() -> Vector2i:
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var placer := ConstructionPlacer.new(map)
	var requests := current_scene.get_node("World/StructureRequests") as StructureRequests
	for offset: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var cell := origin + 2 * offset
		if placer.can_place_geometry(BuildCosts.WALL_BLOCK, [cell]).is_empty():
			if requests.place(BuildCosts.WALL_BLOCK, [cell]):
				return cell
	return Vector2i.MAX


func _save_edit(wall: Vector2i, before: Vector2i) -> bool:
	var wall_path := server_output.get_base_dir().path_join("wall-target")
	var target := FileAccess.open(wall_path + ".tmp", FileAccess.WRITE)
	if target == null:
		return false
	target.store_var(wall)
	target.close()
	if DirAccess.rename_absolute(wall_path + ".tmp", wall_path) != OK:
		return false
	if not await wait_until(
		func() -> bool:
			var host_wall: Array = read_server().get("built_wall", [])
			return (
				host_wall.size() == 3
				and host_wall[2] == str(peer_id())
				and current_scene.get_node(WORLD_MAP).has_wall(wall)
				and balance().x < before.x
			),
		8.0
	):
		return false
	var save_path := server_output.get_base_dir().path_join("edit.json")
	var checkpoint := server_output + ".checkpoint"
	var command := FileAccess.open(checkpoint + ".tmp", FileAccess.WRITE)
	if command == null:
		return false
	command.store_string(save_path)
	command.close()
	if DirAccess.rename_absolute(checkpoint + ".tmp", checkpoint) != OK:
		return false
	return await wait_until(
		func() -> bool:
			return FileAccess.file_exists(save_path) and not FileAccess.file_exists(checkpoint),
		8.0
	)


func _voluntary_leave() -> bool:
	if not await dismiss_away_summary() or not await leave_match():
		return fail_row("voluntary leave did not return to the main menu")
	if not await wait_until(func() -> bool: return players().is_empty(), 8.0):
		return fail_row("host did not see the voluntary leave")
	if not menu_root_visible() or rejoin_visible():
		return fail_row("voluntary leave offered Rejoin")
	print("PASS voluntary leave returned to the main menu")
	return true


func _protected_rejoin() -> bool:
	if not await start_server(SEED_PASSWORD) or not await join_server(SEED_PASSWORD):
		return fail_row("protected server did not admit the player")
	if not await disconnect_until_rejoin():
		return fail_row("protected disconnect did not offer Rejoin")
	await click(REJOIN)
	var field := current_scene.get_node(PASSWORD) as LineEdit
	var cancel := current_scene.get_node(PASSWORD_CANCEL) as Button
	if not await wait_until(field.is_visible_in_tree, 4.0):
		return fail_row("protected Rejoin did not show a password prompt")
	if (
		not field.secret
		or not field.text.is_empty()
		or current_scene.get_node(ADDRESS).text != endpoint()
		or current_scene.get_node(JOIN_PICKER).choice() != APPEARANCE
		or not cancel.is_visible_in_tree()
		or cancel.text != "Cancel"
	):
		return fail_row("protected Rejoin did not show a blank masked prompt and Cancel")
	await click(PASSWORD_CANCEL)
	if not await wait_until(menu_root_visible, 4.0) or field.is_visible_in_tree():
		return fail_row("Cancel did not return to the main menu")
	print("PASS protected Rejoin opened a masked prompt and Cancel returned to the menu")
	return true


func finish(ok: bool) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			var result := FileAccess.open(argument.trim_prefix("--out="), FileAccess.WRITE)
			if result != null:
				result.store_string(JSON.stringify({"ok": ok}))
				result.close()
	done(ok)
