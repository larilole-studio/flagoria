extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42

const OVERLAY := "CanvasLayer2/MainMenu/JoinOverlay/Rows"


func run() -> void:
	step("open Multiplayer")
	if change_scene_to_file(MAIN) != OK:
		_fail("cannot load " + MAIN)
		return
	if not await wait_until(menu_root_visible, START_TIMEOUT_S):
		_fail("no main menu")
		return
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	await click(MULTIPLAYER_BUTTON)
	var udp := PacketPeerUDP.new()
	if udp.bind(0, "127.0.0.1") != OK:
		_fail("cannot reserve an unanswered UDP endpoint")
		return
	var target := "127.0.0.1:%d" % udp.get_local_port()
	await click(MULTIPLAYER_VIEW + "/Actions/AddressEntry")
	var keyboard := current_scene.get_node("CanvasLayer2/MainMenu/LetterKeyboard")
	var punctuation := {".": "Point", ":": "Colon"}
	for character in target:
		var key: String = punctuation.get(character, "Digit" + character)
		await click(str(current_scene.get_path_to(keyboard.find_child(key, true, false))))
	await click(str(current_scene.get_path_to(keyboard.find_child("OK", true, false))))

	step("join the unanswered endpoint")
	await click(JOIN_BUTTON)
	await snapshot("connecting")
	var retry: Button = current_scene.get_node(OVERLAY + "/Actions/Retry")
	if not await wait_until(retry.is_visible_in_tree, 8.0):
		_fail("connection failure did not offer Retry")
		return
	await snapshot("join-failed")

	step("go back to the main menu")
	await click(OVERLAY + "/Actions/Back")
	udp.close()
	if not menu_root_visible():
		_fail("Back to Menu did not return to the main menu")
		return
	done(true)
