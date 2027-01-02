extends SceneTree
## Runs in the loopback namespace prepared by tools/verify_join_domain.sh.

const HostHelpers = preload("res://tests/helpers/dedicated_join_helpers.gd")
const SavedServers = preload("res://Scripts/shell/saved_servers.gd")
const DOMAIN := "join.example.test"
const MENU := "CanvasLayer2/MainMenu"
const ACTIONS := MENU + "/MultiplayerPanel/VBoxContainer/Actions"
const OVERLAY := MENU + "/JoinOverlay/Rows"

var hosts := HostHelpers.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var started := Time.get_ticks_msec()
	var fixture := OS.get_environment("FLAGORIA_JOIN_DOMAIN_FIXTURE")
	if fixture.is_empty():
		printerr("FAIL join_domain: run tools/verify_join_domain.sh")
		quit(1)
		return
	hosts.tree = self
	print("-- join_domain")
	var ok := await _test_secure_join(fixture)
	if ok:
		ok = await _test_udp_fallback()
	if ok:
		ok = await _test_unavailable()
	print("%s join_domain (%d ms)" % ["PASS" if ok else "FAIL", Time.get_ticks_msec() - started])
	quit(0 if ok else 1)


func _start_host(transport: String, protocol: String, port: int) -> Dictionary:
	OS.set_environment("FLAGORIA_SERVER_TRANSPORT", transport)
	OS.set_environment("FLAGORIA_SERVER_PASSWORD", "")
	OS.set_environment("FLAGORIA_SERVER_REQUIRE_INVITE", "0")
	var host := hosts.start_dedicated_test_host(port)
	if host.is_empty():
		return {}
	if not await hosts.wait_for_dedicated_test_host(host, port, protocol):
		printerr(
			(
				"FAIL join_domain: %s host never listened on %d\n%s"
				% [protocol, port, hosts.dedicated_test_host_log(host)]
			)
		)
		hosts.stop_dedicated_test_host(host)
		return {}
	return host


func _test_secure_join(fixture: String) -> bool:
	var host := await _start_host("websocket", "WebSocket", 9800)
	if host.is_empty():
		return false
	var relay := ProjectSettings.globalize_path("res://tests/helpers/join_tls_relay.py")
	var ready := fixture.path_join("relay-ready")
	var pid := OS.create_process(
		"python3", [relay, fixture.path_join("cert.pem"), fixture.path_join("key.pem"), ready]
	)
	var ok := false
	if (
		pid > 0
		and await hosts.wait_until(func() -> bool: return FileAccess.file_exists(ready), 5000)
	):
		ok = await _check_admission("wss://join.example.test")
	else:
		printerr("FAIL join_domain: TLS relay did not listen")
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	hosts.stop_dedicated_test_host(host)
	return ok


func _test_udp_fallback() -> bool:
	var host := await _start_host("enet", "UDP", 9786)
	if host.is_empty():
		return false
	var ok := await _check_admission("join.example.test:9786")
	hosts.stop_dedicated_test_host(host)
	return ok


func _join() -> Node:
	var scene := hosts.mount_main_scene()
	await process_frame
	scene.get_node(MENU + "/RootLayout/Controls/MultiplayerButton").pressed.emit()
	scene.get_node(ACTIONS + "/AddressEntry").text = DOMAIN
	scene.get_node(ACTIONS + "/JoinButton").pressed.emit()
	return scene


func _check_admission(expected: String) -> bool:
	var scene := await _join()
	var started_on_websocket: bool = scene.session_peer is WebSocketMultiplayerPeer
	var hud: CanvasLayer = scene.get_node("CanvasLayer1")
	var admitted := await hosts.wait_until(
		func() -> bool:
			var id: int = scene.multiplayer.get_unique_id()
			return (
				hud.visible
				and id != 1
				and scene.has_node("World/%d" % id)
				and scene.world_params != null
				and scene.world_params.altitude_seed == 2201
			),
		15000
	)
	var used_websocket: bool = scene.multiplayer.multiplayer_peer is WebSocketMultiplayerPeer
	var saved := SavedServers.addresses()
	var ok := (
		started_on_websocket
		and admitted
		and used_websocket == expected.begins_with("wss://")
		and not saved.is_empty()
		and saved[0] == expected
	)
	if not ok:
		printerr(
			(
				(
					"FAIL join_domain: expected %s after admission "
					+ "(WebSocket first=%s, admitted=%s, WebSocket final=%s, recent=%s)"
				)
				% [expected, started_on_websocket, admitted, used_websocket, saved]
			)
		)
	await _drop_join(scene)
	return ok


func _test_unavailable() -> bool:
	var before := SavedServers.addresses()
	var scene := await _join()
	var retry: Button = scene.get_node(OVERLAY + "/Actions/Retry")
	var failed := await hosts.wait_until(retry.is_visible_in_tree, 15000)
	var reason: Label = scene.get_node(OVERLAY + "/Reason")
	var ok := (
		failed
		and reason.is_visible_in_tree()
		and (
			reason.text
			== "Could not reach the server over WebSocket or UDP. The connection timed out."
		)
		and SavedServers.addresses() == before
	)
	if not ok:
		printerr(
			(
				"FAIL join_domain: expected both transports and unchanged recents, got '%s'"
				% reason.text
			)
		)
	await _drop_join(scene)
	return ok


func _drop_join(scene: Node) -> void:
	if scene.session_peer != null:
		scene.session_peer.close()
	scene.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	await hosts.free_ui_scene(scene)
