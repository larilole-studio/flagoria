## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/drives/soldier_formations.gd"

const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const PANEL := "CanvasLayer1/BarracksTrain"


func run() -> void:
	if not await start_game():
		return
	root.size = Vector2i(960, 540)
	var map: WorldMap = current_scene.get_node(WORLD_MAP)
	var requests: SoldierRequests = current_scene.get_node("World/Soldiers")
	var mobs: MobSpawner = current_scene.get_node("World/Mobs")
	mobs.clear_mobs()
	mobs.set_physics_process(false)
	await grant_resources()
	var post := _stage_barracks(map, Vector2(19, 3))
	done(post != Vector2i.MAX and await _upgrade_army(map, requests, post))


func _upgrade_army(map: WorldMap, requests: SoldierRequests, post: Vector2i) -> bool:
	var popup := current_scene.get_node(PANEL) as WorldTooltip
	var armour := popup.get_node("Rows/ArmourButton") as Button
	if not await wait_until(
		func() -> bool: return armour.is_visible_in_tree() and armour.disabled, 3.0
	):
		return false
	var zoom := InputEventKey.new()
	zoom.keycode = KEY_EQUAL
	zoom.ctrl_pressed = true
	zoom.pressed = true
	for notch in 7:
		Input.parse_input_event(zoom)
		await process_frame
	await snapshot("armour-requires-barracks-level-two")
	var anchor: Vector2i = requests.training_offer()["anchor"]
	if not await _unlock_armour_offer(anchor, armour):
		return false
	step("train a recruit while the armour offer is available")
	await click(TRAIN)
	if not await _wait_for_recruit(requests):
		return false
	await snapshot("unarmoured-recruit")
	step("train four more recruits to form a squad")
	for i in 4:
		await click(TRAIN)
	if not await wait_until(
		func() -> bool:
			return requests.soldiers().size() == 1 and requests.soldiers()[0].member_count() == 5,
		9.0
	):
		return false
	var squad := requests.soldiers()[0] as Soldier
	if not await _send_squad(map, squad, post):
		return false
	if not popup.visible:
		await tap_cell(anchor)
	return await _buy_and_train(requests, squad, popup, armour)


func _unlock_armour_offer(anchor: Vector2i, armour: Button) -> bool:
	step("upgrade the barracks to level two")
	await tap_key(KEY_3)
	await tap_cell(anchor)
	var upgrade: Button = current_scene.get_node("CanvasLayer1/ProductionLevel/Rows/Upgrade")
	if not await _click_action(upgrade):
		return false
	await tap_key(KEY_1)
	await tap_cell(anchor)
	return await wait_until(
		func() -> bool: return armour.is_visible_in_tree() and not armour.disabled, 3.0
	)


func _buy_and_train(
	requests: SoldierRequests, squad: Soldier, popup: WorldTooltip, armour: Button
) -> bool:
	if not await wait_until(
		func() -> bool: return armour.is_visible_in_tree() and not armour.disabled, 3.0
	):
		return false
	await snapshot("unarmoured-squad")
	step("buy Armour Upgrade and inspect the same squad")
	var inventory := current_scene.get_node(INVENTORY) as Inventory
	var before := BuildCosts.balance(inventory)
	await click(PANEL + "/Rows/ArmourButton")
	if not await wait_until(func() -> bool: return armour.disabled, 2.0):
		printerr("armour drive: purchase did not complete, offer=", requests.training_offer())
		return false
	if not squad.armoured or BuildCosts.balance(inventory) != before - Vector2i(0, 60):
		printerr(
			"armour drive: squad or payment unchanged ",
			squad.armoured,
			" ",
			before,
			" ",
			BuildCosts.balance(inventory)
		)
		return false
	await snapshot("armoured-squad")
	step("train a new recruit after the upgrade")
	await click(TRAIN)
	if not await _wait_for_recruit(requests, true):
		return false
	await snapshot("armoured-recruit")
	return await _check_bounds(popup)


func _wait_for_recruit(requests: SoldierRequests, armoured := false) -> bool:
	return await wait_until(
		func() -> bool:
			return requests.soldiers().any(
				func(soldier: Soldier) -> bool:
					return soldier.member_count() == 1 and soldier.armoured == armoured
			),
		9.0
	)


func _check_bounds(popup: WorldTooltip) -> bool:
	var original := root.size
	var ok := true
	for size in [
		Vector2i(1920, 1080),
		Vector2i(2400, 1080),
		Vector2i(960, 540),
		Vector2i(1080, 1920),
		original
	]:
		root.size = size
		await process_frame
		await process_frame
		ok = Bounds.check(self, popup, 4) and ok
	return ok
