extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var seed_value := int(OS.get_cmdline_user_args()[0])
	var p := MapGenParams.make_world_defaults()
	if "terrain_stones" in p and OS.get_environment("DENSITY_AFTER") != "1":
		p.set("terrain_stones", false)
	p.altitude_seed = seed_value
	p.moisture_seed = seed_value + 1
	p.temperature_seed = seed_value + 2
	p.items_seed = seed_value + 3
	p.biome_seed = seed_value + 4
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	world.apply_map_params(p)
	var buckets := {}
	var extent := p.archipelago_world_extent
	for x in range(-extent, extent + 1):
		for y in range(-extent, extent + 1):
			var cell := Vector2i(x, y)
			var biome: int = world.biome_at(cell)
			var altitude: float = world.cell_altitude(cell, biome)
			if altitude <= p.water_max_alt:
				continue
			var moist: float = world.moisture.get_noise_2d(x, y)
			var chance: float = world.items_chance.get_noise_2d(x, y)
			var ground: Vector2i = world.ground_tile(altitude, moist, chance, biome)
			var terrain := "grass"
			if ground == TileCatalog.SAND:
				terrain = "sand"
			elif ground == TileCatalog.SWAMP or ground == TileCatalog.SWAMP_SPECIAL:
				terrain = "swamp"
			elif altitude >= p.tree_min_alt:
				terrain = "highland"
			if not buckets.has(biome):
				buckets[biome] = {}
			if not buckets[biome].has(terrain):
				buckets[biome][terrain] = {"land": 0, "wood": 0, "bush": 0, "stone": 0}
			var row: Dictionary = buckets[biome][terrain]
			row.land += 1
			var tile: Vector2i = world.predict_cell(cell)[1]
			if tile in [TileCatalog.TREE, TileCatalog.PINE, TileCatalog.TREE_BUSHY, TileCatalog.TREE_BIRCH_BOTTOM]:
				row.wood += 1
			elif tile == TileCatalog.BUSH:
				row.bush += 1
			elif tile == TileCatalog.STONES:
				row.stone += 1
	print("COUNTS ", seed_value, " ", JSON.stringify(buckets))
	quit()
