extends "res://tests/helpers/test_helpers.gd"


func _test_tuning_defaults_and_live_price() -> int:
	print("-- test_tuning_defaults_and_live_price")
	var expected := {
		&"building.plank_wood": 1.0,
		&"building.wall_block_wood": 3.0,
		&"building.tower_wood": 24.0,
		&"building.castle_wood": 95.0,
		&"building.barracks_wood": 42.0,
		&"building.mine_wood": 15.0,
		&"building.sawmill_stone": 8.0,
		&"building.castle_stone": 70.0,
		&"building.barracks_stone": 24.0,
		&"building.refund_share": 0.5,
		&"building.producer_cap": 20.0,
		&"building_hp.castle": 60.0,
		&"building_hp.barracks": 30.0,
		&"building_hp.tower_wood": 40.0,
		&"building_hp.mine": 25.0,
		&"building_hp.sawmill": 25.0,
		&"building_hp.default": 25.0,
		&"building_damage.sword": 1.0,
		&"points.castle_conquest": 25.0,
		&"mine.cycle_seconds": 30.0,
		&"mine.stone_per_cycle": 4.0,
		&"sawmill.cycle_seconds": 30.0,
		&"sawmill.wood_per_cycle": 6.0,
		&"hand_mining.rock_hits": 4.0,
		&"hand_mining.rock_stone": 1.0,
		&"chopping.tree_hits": 3.0,
		&"chopping.tree_wood": 2.0,
		&"chopping.pine_hits": 3.0,
		&"chopping.pine_wood": 2.0,
		&"chopping.bush_hits": 2.0,
		&"chopping.bush_wood": 1.0,
		&"mobs.progression_seconds": 600.0,
		&"mobs.early_damage": 2.0,
		&"mobs.late_damage": 1.0,
		&"mobs.early_chase_radius": 112.0,
		&"mobs.late_chase_radius": 64.0,
		&"mobs.early_pack_size": 3.0,
		&"mobs.late_pack_size": 1.0,
		&"mobs.early_tough_share": 0.30,
		&"mobs.late_tough_share": 0.03,
		&"mobs.early_routine_hp": 2.0,
		&"mobs.late_routine_hp": 1.0,
		&"trader.wood_price": 5.0,
		&"trader.stone_yield": 2.0,
		&"trader.distance": 5.0,
		&"soldiers.training_wood": 8.0,
		&"soldiers.training_stone": 4.0,
		&"soldiers.train_seconds": 4.0,
		&"soldiers.cap_per_barracks": 20.0,
		&"soldiers.sight_range": 96.0,
		&"soldiers.walk_speed": 48.0,
		&"movement.keyboard_speed": 130.0,
		&"movement.joystick_speed": 60.0,
		&"bomb.max_range": 160.0,
		&"bomb.blast_radius": 40.0,
		&"bomb.fuse_seconds": 1.0,
		&"bomb.cooldown_seconds": 1.5,
		&"bomb.damage": 2.0,
		&"command.blocked_seconds": 2.0,
		&"command.marker_seconds": 3.0,
		&"visuals.cloud_far_speed": 0.5,
		&"visuals.cloud_near_speed": 1.0,
		&"visuals.mine_cart_fps": 5.0,
	}
	var fail := 0
	var defaults := {}
	for entries in Tuning.entries_by_category().values():
		for entry in entries:
			defaults[entry["key"]] = entry["default"]
	if defaults != expected:
		printerr("FAIL tuning defaults: got %s, want %s" % [defaults, expected])
		fail += 1
	Tuning.set_value(&"building.castle_wood", 40.6)
	var changed_price := BuildCosts.price(BuildCosts.CASTLE)
	Tuning.reset_all()
	var restored_price := BuildCosts.price(BuildCosts.CASTLE)
	if changed_price != Vector2i(41, 70) or restored_price != Vector2i(95, 70):
		printerr(
			"FAIL tuning castle price: changed %s, restored %s" % [changed_price, restored_price]
		)
		fail += 1
	if fail == 0:
		print("PASS test_tuning_defaults_and_live_price")
	return fail


func _test_production_level_balance() -> int:
	var expectations := {
		"mine": [[8.0, 40.0, 48.0, 80.0, 88.0, 120.0], Vector2i(285, 145)],
		"sawmill": [[12.0, 60.0, 72.0, 120.0, 132.0, 180.0], Vector2i(280, 140)],
	}
	for kind: String in expectations:
		var expected: Array = expectations[kind]
		if (
			BuildingLevels.valid_upgrade(kind, 0)
			or BuildingLevels.price(kind, 14) != expected[1]
			or BuildingLevels.valid_upgrade(kind, 15)
			or BuildingLevels.price(kind, 15) != Vector2i.ZERO
		):
			printerr("FAIL %s: the last purchase must be level 15" % kind)
			return 1
		var previous := Vector2i.ZERO
		for upgrade in range(1, 15):
			var cost := BuildingLevels.price(kind, upgrade)
			if cost.x <= previous.x or cost.y <= previous.y:
				printerr("FAIL %s: level %d price did not increase" % [kind, upgrade + 1])
				return 1
			previous = cost
		var upgrades := [0, 4, 5, 9, 10, 14]
		for i in upgrades.size():
			var upgrade: int = upgrades[i]
			if BuildingLevels.per_minute(kind, upgrade) != expected[0][i]:
				printerr("FAIL %s: unexpected level %d production rate" % [kind, upgrade + 1])
				return 1
	return 0
