extends "res://tests/helpers/test_helpers.gd"

const TraderGame := preload("res://flagoria_main.tscn")


func _test_trader_authority() -> int:
	print("-- test_trader_authority")
	var scene := TraderGame.instantiate()
	root.add_child(scene)
	var map: TileMap = scene.get_node("World/worldMap")
	var world := map.get_parent()
	scene.world_params = _spawn_params(42, 0.003)
	map.apply_map_params(scene.world_params)
	scene.spawn_mobs()
	var post := world.get_node("Traders") as TraderPost
	var merchant := post.trader()
	if merchant == null:
		printerr("FAIL trader_authority: no trader near the seed-42 spawn")
		scene.free()
		return 1

	var player := _contact_player(world)
	player.name = "1"
	var hp := player.get_node("Health") as PlayerHealth
	var inventory := scene.get_node("Inventory") as Inventory
	inventory.add(Inventory.WOOD, 10)
	player.global_position = merchant.global_position + Vector2(128, 0)
	var too_far := post.host_trade(1, merchant.name, Vector2i(5, 2))
	var bombs_out_of_reach := post.host_buy_bombs(1, merchant.name)
	var armour_out_of_reach := post.host_buy_armour(1, merchant.name, 1)
	player.global_position = merchant.global_position
	var guest := post.host_trade(2, merchant.name, Vector2i(5, 2))
	var changed := post.host_trade(1, merchant.name, Vector2i(4, 2))
	# Overlap exposes the same player the mob contact tick would otherwise hit.
	for frame in 90:
		merchant.think(1.0 / 60.0)
	var ok := (
		not too_far.is_empty()
		and not armour_out_of_reach.is_empty()
		and not bombs_out_of_reach.is_empty()
		and not guest.is_empty()
		and not changed.is_empty()
		and inventory.count_of(Inventory.WOOD) == 10
		and inventory.count_of(Inventory.STONE) == 0
		and hp.health == hp.max_health
		and merchant.state == Mob.State.IDLE
	)
	var invalid := post.host_buy_armour(1, merchant.name, 3)
	var bought := post.host_buy_armour(1, merchant.name, 2)
	var full := post.host_buy_armour(1, merchant.name, 1)
	ok = (
		ok
		and not invalid.is_empty()
		and bought.is_empty()
		and not full.is_empty()
		and hp.armour == 4
		and inventory.count_of(Inventory.WOOD) == 0
		and inventory.count_of(Inventory.STONE) == 0
	)
	var unaffordable := post.host_buy_bombs(1, merchant.name)
	ok = ok and not unaffordable.is_empty() and hp.bombs == 3
	hp.set_bombs(45)
	inventory.add(Inventory.WOOD, 21)
	var bundle := post.host_buy_bombs(1, merchant.name)
	ok = ok and bundle.is_empty() and hp.bombs == 48
	var partial := post.host_buy_bombs(1, merchant.name)
	var full_bombs := post.host_buy_bombs(1, merchant.name)
	ok = (
		ok
		and partial.is_empty()
		and not full_bombs.is_empty()
		and hp.bombs == 50
		and inventory.count_of(Inventory.WOOD) == 5
	)
	scene.free()
	if not ok:
		printerr("FAIL trader_authority: invalid trade or aggressive trader")
		return 1
	print("PASS test_trader_authority")
	return 0


func _test_trader_tap_and_hint() -> int:
	var scene := TraderGame.instantiate()
	root.add_child(scene)
	var map: TileMap = scene.get_node("World/worldMap")
	var world := map.get_parent()
	scene.world_params = _spawn_params(42, 0.003)
	map.apply_map_params(scene.world_params)
	scene.spawn_mobs()
	var post := world.get_node("Traders") as TraderPost
	var merchant := post.trader()
	if merchant == null:
		scene.free()
		printerr("FAIL trader_tap_and_hint: no trader near the seed-42 spawn")
		return 1

	var actor := _contact_player(world)
	var interaction := world.get_node("Interaction") as Interaction
	interaction.player = actor
	var panel := scene.get_node("CanvasLayer1/TraderPanel") as TraderPanel
	scene.get_node("CanvasLayer2/MainMenu").hide()
	var failures := 0
	actor.global_position = merchant.global_position + Vector2(49, 0)
	await process_frame
	await process_frame
	var hint := merchant.get_node_or_null("OfferHint") as RichTextLabel
	if hint == null or hint.is_visible_in_tree():
		printerr("FAIL trader_tap_and_hint: expected a hidden offer hint outside reach")
		failures += 1
	actor.global_position = merchant.global_position + Vector2(48, 0)
	await process_frame
	await process_frame
	if hint == null or not hint.is_visible_in_tree():
		printerr("FAIL trader_tap_and_hint: expected a visible offer hint within reach")
		failures += 1

	for mode: Interaction.Mode in [Interaction.Mode.COMBAT, Interaction.Mode.INTERACT]:
		interaction.set_mode(mode)
		var point := merchant.get_global_transform_with_canvas() * Vector2(0, -8)
		for pressed: bool in [true, false]:
			var event := InputEventScreenTouch.new()
			event.pressed = pressed
			event.position = point
			root.push_input(event, true)
		if not panel.visible or panel.quoted != Vector2i(5, 2):
			printerr("FAIL trader_tap_and_hint: tap did not open the offer in mode ", mode)
			failures += 1
		panel.hide()

	actor.global_position = merchant.global_position + Vector2(49, 0)
	await process_frame
	await process_frame
	if hint != null and hint.is_visible_in_tree():
		printerr("FAIL trader_tap_and_hint: the offer hint stayed visible after leaving reach")
		failures += 1
	scene.free()
	if failures == 0:
		print("PASS test_trader_tap_and_hint")
	return failures
