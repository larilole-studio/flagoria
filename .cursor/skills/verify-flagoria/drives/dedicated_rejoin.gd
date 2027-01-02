extends "res://tests/helpers/dedicated_rejoin_fixture.gd"
## launch: --seed 42


func exercise() -> bool:
	step("join the open server through the relay")
	if not await start_server("") or not await join_server(""):
		return fail_row("open server join failed")
	if not await _resume_open_match():
		return false
	if not await wait_until(match_visible, START_TIMEOUT_S) or not _has_restored_spawn():
		return fail_row("automatically rejoined match did not restore the spawn view")
	if not await dismiss_away_summary():
		return fail_row("rejoined match did not show the away summary")
	await snapshot("rejoined")
	if (
		not await _walk_on_return()
		or not await leave_match()
		or not await wait_until(func() -> bool: return players().is_empty(), 8.0)
		or not await _resume_from_menu()
	):
		return fail_row("could not return to the menu from the open match")
	stop_server()
	return await _protected_rejoin()


func _has_restored_spawn() -> bool:
	var chart := current_scene.get_node("CanvasLayer1/MapChart") as MapChart
	var map := current_scene.get_node("World/worldMap") as TileMap
	var rect := root.get_visible_rect().grow(-1.0)
	for corner in [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y)
	]:
		var cell := map.local_to_map(map.make_canvas_position_local(corner))
		if not map.is_drawn(cell):
			return false
	return chart.explored.explored_count() > 0


func _walk_on_return() -> bool:
	step("walk on the restored spawn terrain")
	var start: Vector2 = hero().position
	for action in ["ui_down", "ui_right", "ui_left", "ui_up"]:
		await hold(action, 12)
		if hero().position.distance_to(start) >= 2.0:
			return true
	return fail_row("movement did not resume on the restored terrain")


func _resume_open_match() -> bool:
	var chart := current_scene.get_node("CanvasLayer1/MapChart") as MapChart
	if not await wait_until(func() -> bool: return chart.explored.explored_count() > 0, 4.0):
		return fail_row("the open match did not explore the starting terrain")
	step("background the app, drop the relay, then resume")
	await hold("ui_down", 12)
	var game := current_scene
	var peer := get_multiplayer().multiplayer_peer
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	drop_link()
	if not await wait_until(
		func() -> bool:
			return peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED,
		8.0
	):
		return fail_row("the background connection did not drop")
	if current_scene != game:
		return fail_row("the client left the match before resume")
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	if not await wait_until(
		func() -> bool:
			var status := visible_status(OVERLAY + "/Status")
			return status == "Reconnecting to %s…" % endpoint(),
		8.0
	):
		return fail_row("resume did not start an automatic rejoin")
	await snapshot("reconnecting")
	return true


func _resume_from_menu() -> bool:
	step("background and resume from the menu after leaving the match")
	var menu_scene := current_scene
	menu_scene.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	menu_scene.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await process_frame
	if current_scene != menu_scene or not menu_root_visible():
		return fail_row("resume attempted to rejoin after an intentional quit")
	return true


func _protected_rejoin() -> bool:
	step("show the disconnect overlay and the protected Rejoin screen")
	if not await start_server(SEED_PASSWORD) or not await join_server(SEED_PASSWORD):
		return fail_row("protected server join failed")
	if not await disconnect_until_rejoin():
		return fail_row("protected connection did not offer Rejoin")
	await snapshot("disconnected")
	await click(REJOIN)
	var field := current_scene.get_node(PASSWORD) as LineEdit
	if not await wait_until(field.is_visible_in_tree, 4.0):
		return fail_row("password screen did not open")
	await snapshot("rejoin-password")
	await click(PASSWORD_CANCEL)
	if not await wait_until(menu_root_visible, 4.0):
		return fail_row("main menu did not open")
	return await _resume_protected_match()


func _resume_protected_match() -> bool:
	if not await join_server(SEED_PASSWORD):
		return fail_row("second protected join failed")

	step("resume before the client detects the dropped protected connection")
	current_scene.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	drop_link()
	current_scene.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	if not await wait_until(
		func() -> bool: return visible_status(JOIN_STATUS) == "Wrong password. Try again.",
		START_TIMEOUT_S
	):
		return fail_row("protected rejoin did not return to Multiplayer with a rejection")
	var field := current_scene.get_node(PASSWORD) as LineEdit
	var address := current_scene.get_node(ADDRESS) as LineEdit
	if not address.is_visible_in_tree() or address.text != endpoint() or not field.text.is_empty():
		return fail_row("rejected rejoin did not prefill the address with a blank password")
	await snapshot("resume-rejected")
	return true
