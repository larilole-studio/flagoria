extends "res://.cursor/skills/verify-flagoria/drives/demolish_construction.gd"


func start_session() -> bool:
	if change_scene_to_file(MAIN) != OK:
		return _fail("cannot load " + MAIN)
	if not await wait_until(menu_root_visible, START_TIMEOUT_S):
		return _fail("demolish client: main menu did not open")
	await click(MULTIPLAYER_BUTTON)
	step("join the demolition host")
	await click(MULTIPLAYER_VIEW + "/Actions/AddressEntry")
	var address := "127.0.0.1:" + OS.get_environment("FLAGORIA_DEMOLISH_PORT")
	var keyboard := current_scene.get_node("CanvasLayer2/MainMenu/LetterKeyboard") as Control
	var punctuation := {".": "Point", ":": "Colon"}
	for character in address:
		var name: String = punctuation.get(character, "Digit" + character)
		var key := keyboard.find_child(name, true, false)
		if key == null:
			return _fail("demolish client: missing address key " + name)
		await click(str(current_scene.get_path_to(key)))
	var confirm := keyboard.find_child("OK", true, false)
	if confirm == null or current_scene.address_entry.text != address:
		return _fail("demolish client: could not enter the host address")
	await click(str(current_scene.get_path_to(confirm)))
	await click(JOIN_BUTTON)
	if not await wait_until(
		func() -> bool: return hero() != null and current_scene.world_params != null,
		START_TIMEOUT_S
	):
		return _fail("demolish client: join did not finish")
	print("VERIFY_READY pid=%d scene=%s" % [OS.get_process_id(), MAIN])
	return true
