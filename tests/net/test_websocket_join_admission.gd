extends "res://tests/helpers/dedicated_join_helpers.gd"

const VERSION_SETTING := "application/config/version"
const JOIN_STATUS := "CanvasLayer2/MainMenu/MultiplayerPanel/VBoxContainer/JoinStatus"


func _test_websocket_join_version_mismatch() -> int:
	print("-- test_websocket_join_version_mismatch")
	var listener := TCPServer.new()
	if listener.listen(0, "127.0.0.1") != OK:
		printerr("FAIL WebSocket version mismatch: could not reserve a TCP port")
		return 1
	var port := listener.get_local_port()
	listener.stop()
	var transport := OS.get_environment("FLAGORIA_SERVER_TRANSPORT")
	var bind_address := OS.get_environment("FLAGORIA_WEBSOCKET_BIND")
	OS.set_environment("FLAGORIA_SERVER_TRANSPORT", "websocket")
	OS.set_environment("FLAGORIA_WEBSOCKET_BIND", "127.0.0.1")
	var host := start_dedicated_test_host(port)
	OS.set_environment("FLAGORIA_SERVER_TRANSPORT", transport)
	OS.set_environment("FLAGORIA_WEBSOCKET_BIND", bind_address)
	if host.is_empty():
		return 1
	var listening := await wait_until(
		func() -> bool:
			return dedicated_test_host_log(host).contains("Dedicated server listening on WebSocket"),
		30000
	)
	if not listening:
		printerr(
			"FAIL WebSocket version mismatch: server did not start\n", dedicated_test_host_log(host)
		)
		stop_dedicated_test_host(host)
		return 1

	var server_version: String = ProjectSettings.get_setting(VERSION_SETTING)
	ProjectSettings.set_setting(VERSION_SETTING, "v99.0.0-test.1")
	var scene := mount_main_scene()
	var status := scene.get_node(JOIN_STATUS) as Label
	var hud := scene.get_node("CanvasLayer1") as CanvasLayer
	scene.address_entry.text = "ws://127.0.0.1:%d" % port
	scene.add_player_joined(port)
	var message := "Server runs version %s, you have v99.0.0-test.1." % server_version
	var rejected := await wait_until(
		func() -> bool:
			return (
				status.is_visible_in_tree()
				and status.text == message
				and scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer
			),
		8000
	)
	var reason := "rejected: server version %s, client version v99.0.0-test.1" % server_version
	var log_text := dedicated_test_host_log(host)
	var passed := rejected and not hud.visible and log_text.count(reason) == 1
	if not passed:
		printerr(
			(
				"FAIL WebSocket version mismatch: expected '%s', saw '%s'\n%s"
				% [message, status.text, log_text]
			)
		)
	scene.session_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	await free_ui_scene(scene)
	ProjectSettings.set_setting(VERSION_SETTING, server_version)
	stop_dedicated_test_host(host)
	if passed:
		print("PASS WebSocket version mismatch")
	return int(not passed)
