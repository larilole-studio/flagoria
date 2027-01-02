extends "res://.cursor/skills/verify-flagoria/drives/place_sawmill.gd"

const LevelDrive := preload("res://.cursor/skills/verify-flagoria/bin/production_level_drive.gd")

const ADDRESS := MULTIPLAYER_VIEW + "/Actions/AddressEntry"
const WORLD_LIST := WORLDS_VIEW + "/Body/ListInset/Scroll/List"
const LEAVE_BUTTON := MENU_PANEL + "/Panel/Margin/VBox/MainMenu"
const CLIENT := "--production-drive-client"


func run() -> void:
	if CLIENT in OS.get_cmdline_user_args():
		var ok := await join_game() and await play_joiner()
		if not ok:
			printerr("production: joiner failed to connect, place, collect, or leave")
		_finished = true
		quit(0 if ok else 1)
		return
	if not await start_game(9786):
		return
	var client_pid := launch_joiner()
	if client_pid == -1:
		_fail("production: could not start the joiner")
		return
	var ok := await _designate_fixture_peer() and await play_host(client_pid)
	if OS.is_process_running(client_pid):
		OS.kill(client_pid)
	done(ok)


func _designate_fixture_peer() -> bool:
	if not await wait_until(
		func() -> bool: return get_multiplayer().get_peers().size() == 1, START_TIMEOUT_S
	):
		printerr("production: the client did not reach the host")
		return false
	var sessions = current_scene.get_node("PlayerSessions")
	if not sessions.set_admin(get_multiplayer().get_peers()[0], true):
		printerr("production: could not designate the signed fixture profile as admin")
		return false
	return true


func play_host(client_pid: int) -> bool:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var output := inventory.count_of(output_resource())
	step("wait for the client placement")
	await wait_until(
		func() -> bool:
			return not placement(map).is_empty() or not OS.is_process_running(client_pid),
		40.0
	)
	var placed := placement(map)
	if placed.is_empty() or placed["owner"] == 1:
		return false
	var sprite := animation_at(map, placed)
	for moment: Array in working_frames():
		step("capture %s" % moment[1])
		if not await capture_frame(sprite, moment[0], moment[1]):
			return false

	step("wait for the client to receive a full cycle's output")
	if not await wait_until(
		func() -> bool:
			return FileAccess.file_exists(marker("paid")) or not OS.is_process_running(client_pid),
		120.0
	):
		return false
	if (
		not FileAccess.file_exists(marker("paid"))
		or inventory.count_of(output_resource()) != output
	):
		return false
	await snapshot("host-after-client-payout")

	step("ask the client to leave through Main menu")
	if (
		not write_marker("leave")
		or not await wait_until(
			func() -> bool:
				return FileAccess.file_exists(marker("left")) and idle_animation(sprite),
			10.0
		)
	):
		return false
	await snapshot("placed-idle")
	step("save and reload with the owner absent")
	return await capture_reload(placed["anchor"])


func join_game() -> bool:
	if change_scene_to_file(MAIN) != OK or not await wait_until(menu_root_visible, START_TIMEOUT_S):
		return false
	await click(MULTIPLAYER_BUTTON)
	var address := current_scene.get_node(ADDRESS) as LineEdit
	if not await wait_until(
		func() -> bool: return address.is_visible_in_tree() and address.size.x > 1.0, 5.0
	):
		return _fail("production: Join Server address field did not open")
	await click(ADDRESS)
	var keyboard := current_scene.get_node("CanvasLayer2/MainMenu/LetterKeyboard") as Control
	if not await wait_until(keyboard.is_visible_in_tree, 5.0):
		return _fail("production: Join Server keyboard did not open")
	for character in "localhost":
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = character.unicode_at(0)
		root.push_input(event)
		await process_frame
	var confirm := keyboard.find_child("OK", true, false) as Control
	if confirm == null:
		return _fail("production: Join Server keyboard has no confirmation key")
	await click(str(current_scene.get_path_to(confirm)))
	if address.text != "localhost":
		printerr("production: localhost address was not entered")
		return false
	step("join localhost")
	await click(JOIN_BUTTON)
	var sessions = current_scene.get_node("PlayerSessions")
	return await wait_until(
		func() -> bool:
			return hero() != null and sessions.is_admin(get_multiplayer().get_unique_id()),
		START_TIMEOUT_S
	)


func play_joiner() -> bool:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var interaction: Interaction = current_scene.get_node(INTERACTION)
	var target: Variant = production_site(map, interaction)
	for action in ["ui_down", "ui_right", "ui_up", "ui_left", "ui_left", "ui_down"]:
		if target != null:
			break
		await _walk(action)
		target = production_site(map, interaction)
	if target == null:
		return false
	var inventory: Inventory = current_scene.get_node(INVENTORY)
	var input := Inventory.WOOD if is_mine() else Inventory.STONE
	var grant := 100 if is_mine() else 999
	await grant_resources("AddWood" if is_mine() else "MaxResources")
	if not await wait_until(func() -> bool: return inventory.count_of(input) >= grant, 5.0):
		printerr("production: host grant did not reach the joiner")
		return false
	var starting_input := inventory.count_of(input)
	var price := 15 if is_mine() else 8
	var output := inventory.count_of(output_resource())
	await click(BUILDINGS)
	await snapshot("client-picker")
	await _choose_building(BuildPlacement.Tool.MINE if is_mine() else BuildPlacement.Tool.SAWMILL)
	await _drag(map, interaction, target, func() -> void: await snapshot("client-preview"))
	if not await wait_until(
		func() -> bool:
			return (
				placement(map).get("owner") == get_multiplayer().get_unique_id()
				and inventory.count_of(input) == starting_input - price
			),
		5.0
	):
		return false
	if not await collect_output(animation_at(map, placement(map)), inventory, output):
		return false
	if (
		not write_marker("paid")
		or not await wait_until(
			func() -> bool: return FileAccess.file_exists(marker("leave")), 15.0
		)
	):
		return false
	await click(MENU_BUTTON)
	await click(LEAVE_BUTTON)
	return await wait_until(menu_root_visible, 5.0) and write_marker("left")


func collect_output(sprite: AnimatedSprite2D, inventory: Inventory, output: int) -> bool:
	var hud: ResourceHud = current_scene.find_child("ResourceHud", true, false)
	for moment: Array in working_frames():
		if not await capture_frame(sprite, moment[0], "client-" + moment[1]):
			return false
	var label := hud.stone_label if is_mine() else hud.label
	if inventory.count_of(output_resource()) != output or label.text != str(output):
		return false
	await snapshot("client-before-payout")
	var payout := 4 if is_mine() else 6
	var producers := current_scene.get_node("World/ProductionUpgrades") as ProductionUpgrades
	var owner := get_multiplayer().get_unique_id()
	var expected := Vector2i(0, payout) if is_mine() else Vector2i(payout, 0)
	if not await wait_until(
		func() -> bool: return producers.stockpile_for(owner) == expected, 120.0
	):
		return false
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var anchor: Vector2i = placement(map)["anchor"]
	if not await LevelDrive.collect(self, anchor, "client-stockpile"):
		return false
	var paid_balance := output + payout
	if not await wait_until(
		func() -> bool:
			return (
				inventory.count_of(output_resource()) == paid_balance
				and label.text == str(paid_balance)
			),
		5.0
	):
		return false
	await capture_client_payout()
	return true


func launch_joiner() -> int:
	var args := ["--path", ProjectSettings.globalize_path("res://")]
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	else:
		args.append_array(["--rendering-driver", "opengl3"])
	args.append_array(["--script", (get_script() as Script).resource_path, "--", CLIENT])
	# Share drive evidence while keeping each player's settings, saves and cache separate.
	var xdg := {}
	for key in ["XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"]:
		xdg[key] = OS.get_environment(key)
		var scratch := String(xdg[key]).path_join("production-joiner")
		DirAccess.make_dir_recursive_absolute(scratch)
		OS.set_environment(key, scratch)
	var pid := OS.create_process(OS.get_executable_path(), args)
	for key in xdg:
		OS.set_environment(key, xdg[key])
	return pid


func marker(kind: String) -> String:
	return OS.get_environment("VERIFY_EVIDENCE_DIR").path_join("client-" + kind)


func write_marker(kind: String) -> bool:
	var file := FileAccess.open(marker(kind), FileAccess.WRITE)
	if file == null:
		return false
	file.close()
	return true


func is_mine() -> bool:
	return false


func output_resource() -> StringName:
	return Inventory.STONE if is_mine() else Inventory.WOOD


func working_frames() -> Array:
	if is_mine():
		return [[7, "outbound"], [12, "parked"], [18, "inbound"]]
	return [[0, "saw-retracted"], [3, "saw-extended"]]


func production_site(map: TileMap, interaction: Interaction) -> Variant:
	var placer := ConstructionPlacer.new(map)
	var kind := BuildCosts.MINE if is_mine() else BuildCosts.SAWMILL
	for cell in _nearby_cells(map, interaction):
		if placer.can_place_geometry(kind, [cell]).is_empty():
			return cell
	return null


func placement(map: TileMap) -> Dictionary:
	var kind := "mine" if is_mine() else "sawmill"
	for placed: Dictionary in map.placed_structures().values():
		if placed["name"] == kind:
			return map.structure_placement_at(placed["anchor"])
	return {}


func animation_at(map: TileMap, placed: Dictionary) -> AnimatedSprite2D:
	var prefix := "MineCart" if is_mine() else "SawmillAnim"
	return map.get_node_or_null("%s_%d" % [prefix, placed["id"]]) as AnimatedSprite2D


func idle_animation(sprite: AnimatedSprite2D) -> bool:
	var idle_frame := MineCart.IDLE_FRAME if is_mine() else 0
	return (
		sprite != null
		and not sprite.is_playing()
		and sprite.frame == idle_frame
		and (is_mine() or not saw_sound(sprite).playing)
	)


func saw_sound(sprite: AnimatedSprite2D) -> AudioStreamPlayer2D:
	return sprite.get_node("SawingSound") as AudioStreamPlayer2D


func capture_frame(sprite: AnimatedSprite2D, frame: int, label: String) -> bool:
	if (
		sprite == null
		or not await wait_until(
			func() -> bool: return sprite.is_playing() and sprite.frame == frame, 6.0
		)
	):
		return false
	if not is_mine() and frame == 0 and not saw_sound(sprite).playing:
		return false
	await snapshot(label)
	return true


func _reload() -> bool:
	if not await menu_save():
		return false
	await click(LEAVE_BUTTON)
	if not await wait_until(menu_root_visible, 10.0):
		return false
	await click(WORLDS_BUTTON)
	var list: ItemList = current_scene.get_node(WORLD_LIST)
	if list.item_count != 1:
		return false
	var at := to_window(list, list.get_item_rect(0).get_center())
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
	await click(WORLDS_VIEW + "/Body/Actions/Load")
	return await wait_until(func() -> bool: return hero() != null, 10.0)


func capture_reload(anchor: Vector2i) -> bool:
	if not await _reload():
		return false
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var restored := placement(map)
	if restored.get("anchor") != anchor or not idle_animation(animation_at(map, restored)):
		return false
	await snapshot("reloaded-idle")
	return true


func capture_client_payout() -> void:
	pass
