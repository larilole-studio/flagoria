extends "res://tests/helpers/dedicated_join_helpers.gd"
## Main Menu Join accepts a hostname or IPv4 address with an optional port.

const JoinAddress = preload("res://Scripts/net/join_address.gd")
const SavedServers = preload("res://Scripts/shell/saved_servers.gd")
const LIST := "CanvasLayer2/MainMenu/MultiplayerPanel/VBoxContainer/SavedScroll/SavedServers"
const ADDRESS := "CanvasLayer2/MainMenu/MultiplayerPanel/VBoxContainer/Actions/AddressEntry"
const STATUS := "CanvasLayer2/MainMenu/MultiplayerPanel/VBoxContainer/JoinStatus"
const JOIN := "CanvasLayer2/MainMenu/MultiplayerPanel/VBoxContainer/Actions/JoinButton"


func _test_join_port_button() -> int:
	print("-- test_join_port_button")
	var fail := 0
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var menu: Control = scene.get_node("CanvasLayer2/MainMenu")
	scene.get_node("CanvasLayer2/MainMenu/RootLayout/Controls/MultiplayerButton").pressed.emit()
	var hud: CanvasLayer = scene.get_node("CanvasLayer1")
	var address: LineEdit = scene.get_node(ADDRESS)
	var status: Label = scene.get_node(STATUS)
	var join: Button = scene.get_node(JOIN)
	var saved_before := SavedServers.addresses()
	var requested := []
	menu.new_player_joined.connect(func(port: int) -> void: requested.append(port))

	for row in [
		[":9799", JoinAddress.ERROR_ADDRESS],
		["host:", JoinAddress.ERROR_ADDRESS],
		["host:abc", JoinAddress.ERROR_ADDRESS],
		["host:0", JoinAddress.ERROR_PORT],
		["host:65536", JoinAddress.ERROR_PORT],
		["::1", JoinAddress.ERROR_UNSUPPORTED],
		["[::1]:9799", JoinAddress.ERROR_UNSUPPORTED],
		["host:1:2", JoinAddress.ERROR_UNSUPPORTED],
		["udp://", JoinAddress.ERROR_ADDRESS],
		["ftp://host", JoinAddress.ERROR_WEBSOCKET],
		["ws://", JoinAddress.ERROR_WEBSOCKET],
		["wss://host:65536/play", JoinAddress.ERROR_WEBSOCKET],
	]:
		address.text = row[0]
		join.pressed.emit()
		if (
			not menu.visible
			or hud.visible
			or not status.is_visible_in_tree()
			or status.text != row[1]
			or address.text != row[0]
			or not requested.is_empty()
		):
			printerr("FAIL join_port_button: rejection of '%s' showed '%s'" % [row[0], status.text])
			fail += 1

	var udp := PacketPeerUDP.new()
	if udp.bind(0, "127.0.0.1") != OK:
		printerr("FAIL join_port_button: could not reserve an unanswered UDP endpoint")
		_drop_scene(scene)
		await process_frame
		return fail + 1
	var port := udp.get_local_port()
	var target := "127.0.0.1:%d" % port
	address.text = target
	join.pressed.emit()
	var overlay := menu.get_node_or_null("JoinOverlay") as Control
	if overlay == null or not overlay.is_visible_in_tree() or hud.visible:
		printerr("FAIL join_port_button: unanswered join did not show a connecting overlay")
		_drop_scene(scene)
		await process_frame
		return fail + 1
	var feedback: Label = overlay.get_node("Rows/Status")
	var cancel: Button = overlay.get_node("Rows/Actions/Cancel")
	var retry: Button = overlay.get_node("Rows/Actions/Retry")
	if feedback.text != "Connecting to %s…" % target or not cancel.is_visible_in_tree():
		printerr("FAIL join_port_button: connecting status or Cancel missing for '%s'" % target)
		fail += 1
	var budget := WaitBudget.new(8000)
	while not retry.is_visible_in_tree() and budget.has_time():
		await process_frame
	var reason: Label = overlay.get_node("Rows/Reason")
	if (
		not retry.is_visible_in_tree()
		or not overlay.get_node("Rows/Actions/Back").is_visible_in_tree()
		or not reason.is_visible_in_tree()
		or reason.text != "Could not reach the server over UDP. The connection timed out."
		or requested != [port]
		or cancel.is_visible_in_tree()
		or hud.visible
		or not feedback.is_visible_in_tree()
		or feedback.text != "Could not join " + target
		or not scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer
	):
		printerr("FAIL join_port_button: deadline showed '%s'" % feedback.text)
		fail += 1

	retry.pressed.emit()
	if (
		not cancel.is_visible_in_tree()
		or retry.is_visible_in_tree()
		or feedback.text != "Connecting to %s…" % target
		or address.text != target
		or hud.visible
	):
		printerr("FAIL join_port_button: Retry did not reconnect to '%s'" % target)
		fail += 1
	cancel.pressed.emit()
	await process_frame
	if (
		overlay.is_visible_in_tree()
		or not address.is_visible_in_tree()
		or address.text != target
		or hud.visible
		or not scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer
	):
		printerr("FAIL join_port_button: Cancel did not close the peer and restore Multiplayer")
		fail += 1
	udp.close()

	for blank in ["", "   "]:
		address.text = blank
		join.pressed.emit()
		if (
			not menu.visible
			or hud.visible
			or not status.is_visible_in_tree()
			or status.text != "Enter the host's IP address"
			or address.text != blank
		):
			printerr("FAIL join_port_button: blank retry showed '%s'" % status.text)
			fail += 1

	if SavedServers.addresses() != saved_before:
		printerr("FAIL join_port_button: an unsuccessful Join changed saved servers")
		fail += 1

	address.text = "localhost"
	var emitted_before := requested.size()
	join.pressed.emit()
	if (
		not overlay.is_visible_in_tree()
		or hud.visible
		or status.is_visible_in_tree()
		or address.text != "localhost"
		or requested.size() != emitted_before + 1
		or requested.back() != 9786
	):
		printerr("FAIL join_port_button: default retry gave join requests %s" % [requested])
		fail += 1
	_drop_scene(scene)
	await process_frame

	# Exercise address forms independently of DNS and of whether a host is listening.
	for row in [
		["   ", "localhost", 9786, ""],
		["localhost", "localhost", 9786, ""],
		["127.0.0.1", "127.0.0.1", 9786, ""],
		[" Join-Example.test/// ", "Join-Example.test", 9786, "wss://join-example.test:443"],
		["udp://join-example.test/", "join-example.test", 9786, ""],
		["join-example.test:9799", "join-example.test", 9799, ""],
		["127.0.0.1:65535", "127.0.0.1", 65535, ""],
		["localhost:9799", "localhost", 9799, ""],
	]:
		var parsed := JoinAddress.parse(row[0])
		if (
			not parsed["ok"]
			or parsed["host"] != row[1]
			or parsed["port"] != row[2]
			or parsed.get("websocket_url", "") != row[3]
		):
			printerr("FAIL join_port_button: '%s' parsed as %s" % [row[0], parsed])
			fail += 1
	for row in [
		[
			"wss://Play.Example.test/Game",
			"wss://play.example.test/Game",
			443,
			"wss://play.example.test:443/Game"
		],
		["ws://localhost", "ws://localhost", 80, "ws://localhost:80"],
		["ws://localhost:9800/", "ws://localhost:9800", 9800, "ws://localhost:9800"],
		[" https://Host.test/game ", "wss://host.test/game", 443, "wss://host.test:443/game"],
		["http://Host.test/", "ws://host.test", 80, "ws://host.test:80"],
		[
			"wss://host.test:9443/game/?q=/",
			"wss://host.test:9443/game/?q=/",
			9443,
			"wss://host.test:9443/game/?q=/"
		],
	]:
		var parsed := JoinAddress.parse(row[0])
		if (
			not parsed["ok"]
			or parsed["endpoint"] != row[1]
			or parsed["port"] != row[2]
			or parsed["websocket_url"] != row[3]
		):
			printerr("FAIL join_port_button: '%s' parsed as %s" % [row[0], parsed])
			fail += 1
	if fail == 0:
		print("PASS test_join_port_button")
	return fail


func _drop_scene(scene) -> void:
	scene.session_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	scene.queue_free()


func _test_join_port_dedicated() -> int:
	## A headless `--server` on a free port, then Join through the button at
	## 127.0.0.1:port and localhost:port. Each client gets a World player and
	## the server spawns no player 1. An invalid address on the same menu
	## does not block the following join. Time cost: ~8 s in verify, and
	## ~8 s x 8 on the full netcode-stress tier (one scenario, 4 at a time).
	print("-- test_join_port_dedicated")
	await process_frame
	var port := _free_udp_port()
	if port == 0:
		printerr("FAIL join_port_dedicated found no free UDP port")
		return 1
	var host := await ready_dedicated_test_host(port, "join_port_dedicated")
	if host.is_empty():
		return 1
	var pid: int = host["pid"]
	var fail := 0
	fail += await _button_join(pid, "host:abc", JoinAddress.ERROR_ADDRESS, false)
	var ip_address := "127.0.0.1:%d" % port
	var hostname := "localhost:%d" % port
	if fail == 0:
		fail += await _button_join(pid, "  %s  " % ip_address, "", true)
	if fail == 0:
		fail += await _button_join(pid, hostname, "", true)
	if fail == 0:
		fail += await _button_join(pid, ip_address, "", true, true)
	var saved := SavedServers.addresses()
	if (
		saved.size() < 2
		or saved[0] != ip_address
		or saved[1] != hostname
		or saved.count(ip_address) != 1
	):
		printerr(
			"FAIL join_port_dedicated: expected both successful addresses in most recent order"
		)
		fail += 1
	stop_dedicated_test_host(host)
	if fail == 0:
		print("PASS test_join_port_dedicated (port %s)" % port)
	return fail


func _button_join(
	pid: int, typed: String, error_text: String, want_player: bool, use_saved := false
) -> int:
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var menu: Node = scene.get_node("CanvasLayer2/MainMenu")
	scene.get_node("CanvasLayer2/MainMenu/RootLayout/Controls/MultiplayerButton").pressed.emit()
	var hud: CanvasLayer = scene.get_node("CanvasLayer1")
	var status: Label = scene.get_node(STATUS)
	var field: LineEdit = scene.get_node(ADDRESS)
	if use_saved:
		for row: Button in scene.get_node(LIST).get_children():
			if row.text == typed:
				row.pressed.emit()
				break
		if field.text != typed:
			printerr("FAIL join_port_dedicated: saved row did not fill the address field")
			_drop_scene(scene)
			await process_frame
			return 1
	else:
		field.text = typed
	scene.get_node(JOIN).pressed.emit()
	var fail := 0
	if not want_player:
		if not menu.visible or hud.visible or status.text != error_text:
			printerr(
				(
					"FAIL join_port_dedicated reject '%s' status='%s' menu=%s"
					% [typed, status.text, menu.visible]
				)
			)
			fail = 1

	else:
		var budget := WaitBudget.new(30000)
		var client_id := 0
		var world: Node = scene.get_node("World")
		while budget.has_time() and OS.is_process_running(pid):
			client_id = scene.multiplayer.get_unique_id()
			var params_ok: bool = (
				scene.world_params != null and scene.world_params.altitude_seed != 0
			)
			if params_ok and client_id != 1 and world.has_node(str(client_id)) and hud.visible:
				break
			await process_frame
		if not OS.is_process_running(pid):
			printerr("FAIL join_port_dedicated server exited before '%s' joined" % typed)
			fail = 1
		elif (
			scene.world_params == null or not world.has_node(str(client_id)) or world.has_node("1")
		):
			printerr(
				(
					"FAIL join_port_dedicated '%s' player=%s params=%s node1=%s"
					% [typed, client_id, scene.world_params != null, world.has_node("1")]
				)
			)
			fail = 1
		elif menu.visible or not hud.visible:
			printerr("FAIL join_port_dedicated: successful Join did not enter the match")
			fail = 1
		elif scene.get_node(ADDRESS).text != typed:
			printerr("FAIL join_port_dedicated: Join rewrote '%s'" % typed)
			fail += 1
	_drop_scene(scene)
	await process_frame
	return fail
