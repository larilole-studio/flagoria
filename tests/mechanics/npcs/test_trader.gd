extends "res://tests/helpers/test_helpers.gd"


func _test_trader_authority() -> int:
	print("-- test_trader_authority")
	var scene = load("res://flagoria_main.tscn").instantiate()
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
	var too_far := post.host_trade(1, &"Trader", Vector2i(5, 2))
	player.global_position = merchant.global_position
	var guest := post.host_trade(2, &"Trader", Vector2i(5, 2))
	var changed := post.host_trade(1, &"Trader", Vector2i(4, 2))
	# Overlap exposes the same player the mob contact tick would otherwise hit.
	for frame in 90:
		merchant.think(1.0 / 60.0)
	var ok := (
		not too_far.is_empty()
		and not guest.is_empty()
		and not changed.is_empty()
		and inventory.count_of(Inventory.WOOD) == 10
		and inventory.count_of(Inventory.STONE) == 0
		and hp.health == hp.max_health
		and merchant.state == Mob.State.IDLE
	)
	scene.free()
	if not ok:
		printerr("FAIL trader_authority: invalid trade or aggressive trader")
		return 1
	print("PASS test_trader_authority")
	return 0
