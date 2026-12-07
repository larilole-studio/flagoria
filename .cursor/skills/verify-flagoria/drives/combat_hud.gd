extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 42
## Combat and HUD drive: the HUD a new hero sees, a plain swing, an aimed
## touch swing off the four-way axes, and the in-game menu blocking an aim.
## Start it with `bin/launch.sh drives/combat_hud.gd` (any seed).

const HEARTS := "CanvasLayer1/HeartsHud"
const SCORE := "CanvasLayer1/ScoreHud"
const ATTACK_BUTTON := "CanvasLayer1/TouchScreenButton"
const RESUME_BUTTON := "CanvasLayer1/InGameMenu/Pause/Panel/Margin/VBox/Resume"
const SETTINGS_BUTTON := MENU_PANEL + "/Panel/Margin/VBox/Settings"
const SETTINGS_PAGE := MENU_PANEL + "/Panel/Margin/Settings"
const QUIT_PROMPT := "QuitLayer/QuitPrompt"
const QUIT_DIM := QUIT_PROMPT + "/Dim"
const QUIT_DIALOG := QUIT_DIM + "/Panel"
const QUIT_BUTTONS := QUIT_DIALOG + "/Margin/VBox/Buttons/"
const FULL_HEALTH := 6  ## half-hearts (Scripts/player/player_health.gd)
## The aimed swing: a drag this far from the button's centre (viewport px,
## past the 8 px dead zone) at this angle. -60 degrees is 30 degrees right of
## Up, so the hero faces Up and the swing turns +30 degrees.
const DRAG_PX := 30.0
const DRAG_DEG := -60.0
const EXPECT_TURN_DEG := 30.0
const SWING_TIMEOUT_S := 2.0


func run() -> void:
	if DisplayServer.get_name() != "headless":
		var configured := OS.get_environment("VERIFY_WINDOW_SIZE").split("x")
		var window_size := Vector2i(1280, 720)
		if configured.size() == 2:
			window_size = Vector2i(configured[0].to_int(), configured[1].to_int())
		root.size = window_size
		DisplayServer.window_set_size(window_size)
		for frame in 12:
			await process_frame
		if DisplayServer.window_get_size() != window_size:
			_fail("could not size the Pause menu drive to %s" % window_size)
			return
	if not await start_game():
		return
	var ok := true
	step("hud")
	var hearts := current_scene.find_child("HeartsHud", true, false)
	var score: Label = current_scene.find_child("ScoreHud", true, false) as Label
	var points: Points = current_scene.get_node("Points")
	var shown := await wait_until(
		func() -> bool: return score.text == "%d" % points.total_of(1), 2.0
	)
	print("combat_hud: hearts %d/%d, score '%s'" % [hearts.current, hearts.maximum, score.text])
	ok = ok and hearts.current == FULL_HEALTH and hearts.maximum == FULL_HEALTH and shown
	await snapshot("start")

	step("swing")
	var facing: String = hero().lastAnimDirection
	await tap("attack")
	var swung := await wait_until(func() -> bool: return hero().isAttacking, SWING_TIMEOUT_S)
	print("combat_hud: plain swing %s, facing %s -> %s" % [swung, facing, hero().lastAnimDirection])
	ok = ok and swung and hero().lastAnimDirection == facing
	await wait_until(func() -> bool: return not hero().isAttacking, SWING_TIMEOUT_S)

	step("aim")
	var aim: Node = hero().get_node("AttackAim")
	var offset := Vector2.from_angle(deg_to_rad(DRAG_DEG)) * DRAG_PX
	await touch_drag(
		offset,
		func() -> void:
			print(
				(
					"combat_hud: aiming %s toward %s at %.0f deg"
					% [aim.aiming, aim.aim_direction(), rad_to_deg(aim.aim_angle())]
				)
			)
			ok = ok and aim.aiming and aim.aim_direction() == "Up"
	)
	swung = await wait_until(func() -> bool: return hero().isAttacking, SWING_TIMEOUT_S)
	var turn := rad_to_deg(hero().swing_turn)
	print(
		(
			"combat_hud: aimed swing %s, facing %s, turn %.0f deg"
			% [swung, hero().lastAnimDirection, turn]
		)
	)
	ok = ok and swung and hero().lastAnimDirection == "Up" and absf(turn - EXPECT_TURN_DEG) < 1.0
	await snapshot("aimed-swing")
	await wait_until(func() -> bool: return not hero().isAttacking, SWING_TIMEOUT_S)

	step("menu")
	await click(MENU_BUTTON)
	var panel: Control = current_scene.get_node(MENU_PANEL)
	var opened := await wait_until(func() -> bool: return panel.is_visible_in_tree(), 5.0)
	await touch_drag(
		offset,
		func() -> void:
			print("combat_hud: menu open %s, aiming %s" % [opened, aim.aiming])
			ok = ok and opened and not aim.aiming
	)
	for i in range(10):
		await physics_frame
	print("combat_hud: swing under the menu %s" % hero().isAttacking)
	ok = ok and not hero().isAttacking
	await snapshot("menu-open")
	if not await _visit_pause_settings():
		return
	await click(RESUME_BUTTON)
	await process_frame
	print("combat_hud: menu closed %s" % (not panel.is_visible_in_tree()))
	ok = ok and not panel.is_visible_in_tree()
	step("sword-los")
	ok = ok and await _sword_los_shots()

	if not ok:
		done(false)
		return
	await _quit_prompt(panel)


func _quit_prompt(menu: Control) -> void:
	step("request a window close and check the modal quit actions")
	# Desktop close arrives as a window-manager notification.
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	await process_frame
	var dim: Control = current_scene.get_node(QUIT_DIM)
	if not dim.is_visible_in_tree() or paused:
		_fail("window close did not open the quit prompt over the running match")
		return
	await snapshot("quit-confirmation")
	var dialog: Control = current_scene.get_node(QUIT_DIALOG)
	var viewport := root.get_visible_rect()
	for button_name in ["Cancel", "Quit"]:
		var button: Button = current_scene.get_node(QUIT_BUTTONS + button_name)
		var rect := button.get_global_rect()
		if (
			not button.is_visible_in_tree()
			or not dialog.get_global_rect().encloses(rect)
			or not viewport.encloses(rect)
		):
			_fail("%s does not fit inside the quit dialog and viewport" % button_name)
			return
	await click(MENU_BUTTON)
	if menu.is_visible_in_tree() or not dim.is_visible_in_tree():
		_fail("the quit dimmer let a click reach the Pause menu")
		return
	await click(QUIT_BUTTONS + "Cancel")
	if dim.is_visible_in_tree():
		_fail("Cancel did not dismiss the quit prompt")
		return

	step("dismiss the quit prompt with Escape")
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await tap_key(KEY_ESCAPE)
	if dim.is_visible_in_tree() or menu.is_visible_in_tree():
		_fail("Escape did not dismiss just the quit prompt")
		return

	step("confirm quit and check that it closes the session")
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	var prompt := current_scene.get_node(QUIT_PROMPT)
	prompt.connect(
		&"quit_confirmed",
		func() -> void: done(get_multiplayer().multiplayer_peer is OfflineMultiplayerPeer)
	)
	await click(QUIT_BUTTONS + "Quit")
	done(false)


func _visit_pause_settings() -> bool:
	step("open Pause Settings and return with Back")
	var menu_rows: Control = current_scene.get_node(RESUME_BUTTON.get_base_dir())
	var settings: Control = current_scene.get_node(SETTINGS_PAGE)
	if settings.is_visible_in_tree() or not menu_rows.is_visible_in_tree():
		return _fail("Pause did not open at the choices")
	await click(SETTINGS_BUTTON)
	var music: HSlider = settings.get_node("MusicVolumeRow/MusicVolume")
	var sfx: HSlider = settings.get_node("SFXVolumeRow/SFXVolume")
	if (
		menu_rows.is_visible_in_tree()
		or not music.is_visible_in_tree()
		or not sfx.is_visible_in_tree()
	):
		return _fail("Settings did not replace the Pause choices with both volume controls")
	await snapshot("pause-settings")
	await click(SETTINGS_PAGE + "/Back")
	if not menu_rows.is_visible_in_tree() or settings.is_visible_in_tree():
		return _fail("Settings Back did not return to Pause")
	await tap_key(KEY_ENTER)
	if not settings.is_visible_in_tree():
		return _fail("Back did not return focus to the Settings button")
	await tap_key(KEY_ESCAPE)
	return menu_rows.is_visible_in_tree() or _fail("Escape did not return to Pause")


## Paint a closed pad east of the hero with a palisade, then an open gate;
## place a slime past each; snapshot the blocked swing and the clear gap.
## Headless tests cover the hit/miss; these shots are the player-facing proof (#339).
func _sword_los_shots() -> bool:
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var mobs_root: Node = current_scene.get_node("World/Mobs")
	var h := hero()
	var stand: Vector2i = map.local_to_map(map.to_local(h.global_position))
	var mid: Vector2i = stand + Vector2i(4, 0)
	# Clean grass pad so no leftover trees/walls sit on the ray.
	for x in range(mid.x - 2, mid.x + 3):
		for y in range(mid.y - 2, mid.y + 3):
			var c := Vector2i(x, y)
			map.set_cell(0, c, TileCatalog.SOURCE_ID, TileCatalog.GRASS_A)
			map.erase_cell(1, c)
	map.set_cell(1, mid, TileCatalog.SOURCE_ID, TileCatalog.PALISADE_H)
	var mob: Mob = load("res://Mobs/mob.tscn").instantiate()
	mob.mob_type = "slime" if "slime" in MobCatalog.names() else MobCatalog.names()[0]
	mobs_root.add_child(mob)
	mob.hp = 99
	var mid_c: Vector2 = map.to_global(map.map_to_local(mid))
	h.global_position = mid_c + Vector2(-8, 3)
	mob.position = mid_c + Vector2(8, -MobCatalog.HURTBOX_Y)
	for i in 8:
		await physics_frame
	var hp0: int = mob.hp
	h.attack_animation("Right", 0.0)
	await wait_until(func() -> bool: return not h.isAttacking, SWING_TIMEOUT_S)
	for i in 3:
		await physics_frame
	var blocked := mob.hp == hp0
	print("combat_hud: wall LOS blocked=%s (hp %s -> %s)" % [blocked, hp0, mob.hp])
	await snapshot("wall-blocks")

	map.erase_cell(1, mid)
	for i in 2:
		await physics_frame
	# V-open: posts on the north/south edges, gap east-west — same Right swing
	# geometry as the closed wall shot above.
	map.set_cell(1, mid, TileCatalog.SOURCE_ID, TileCatalog.PALISADE_GATE_V_OPEN)
	h.global_position = mid_c + Vector2(-8, 3)
	mob.position = mid_c + Vector2(8, -MobCatalog.HURTBOX_Y)
	mob.hp = 99
	while mob.state == Mob.State.HURT:
		await physics_frame
	for i in 10:
		await physics_frame
	hp0 = mob.hp
	var clear := AttackAim.clear_shot(
		h.get_world_2d().direct_space_state,
		h.to_global(AttackAim.ORIGIN),
		mob.hurt_box.global_position,
		[h.get_rid()]
	)
	var through := false
	var saw_overlap := false
	for attempt in 2:
		mob.hp = 99
		hp0 = mob.hp
		h.attack_animation("Right", 0.0)
		saw_overlap = false
		while h.isAttacking:
			for a in mob.hurt_box.get_overlapping_areas():
				if a.get_parent() and a.get_parent().get_parent() == h:
					saw_overlap = true
			await physics_frame
		for i in 3:
			await physics_frame
		through = mob.hp < hp0 or saw_overlap
		if through:
			break
		await physics_frame
	print(
		(
			"combat_hud: open-gate clear=%s overlap=%s hit=%s (hp %s -> %s)"
			% [clear, saw_overlap, through, hp0, mob.hp]
		)
	)
	# Gap must be clear (LOS); a landed swing or overlap proves the hit still works.
	through = clear and through
	await snapshot("open-gate-hits")
	mob.queue_free()
	return blocked and through


## A finger lands on the attack button's centre, drags `offset` (viewport px)
## away, `while_held` runs, and the finger lifts there.
func touch_drag(offset: Vector2, while_held: Callable) -> void:
	var button = current_scene.get_node(ATTACK_BUTTON)
	var center: Vector2 = button.aim_center()
	var to_win := root.get_final_transform()
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.position = to_win * center
	var drag := InputEventScreenDrag.new()
	drag.position = to_win * (center + offset)
	var lift := InputEventScreenTouch.new()
	lift.position = drag.position
	for e in [press, drag]:
		Input.parse_input_event(e)
		await process_frame
		await process_frame
	while_held.call()
	Input.parse_input_event(lift)
	await process_frame
	await process_frame
