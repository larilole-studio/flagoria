extends SceneTree
## Reproducible, tile-scale mockups for the swamp design review.
## Run with `-- --seed=42 --out=/path/to/swamp`.

const CROP := Vector2i(24, 18)
const TILE_SIZE := 16
const SUFFIXES := ["current", "connected-pools", "mud-flats"]
const WIDE_PIXELS := 512  # 4096 tiles at step 8.
const WIDE_PAD := 4
const WIDE_LEGEND_WIDTH := 24
const WIDE_DENSE := 0xe05aa8ff
const WIDE_SWAMP := 0x7b4f2aff


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var seed_value := 42
	var output := "res://artifacts/out/swamp"
	var wide_path := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			seed_value = int(argument.trim_prefix("--seed="))
		elif argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
		elif argument.begins_with("--wide="):
			wide_path = argument.trim_prefix("--wide=")
	var scene = load("res://flagoria_main.tscn").instantiate()
	root.add_child(scene)
	var world = scene.get_node("World/worldMap")
	var params := MapGenParams.make_world_defaults()
	params.altitude_seed = seed_value
	params.moisture_seed = seed_value + 1
	params.temperature_seed = seed_value + 2
	params.items_seed = seed_value + 3
	params.biome_seed = seed_value + 4
	world.apply_map_params(params)
	var origin := _crop_origin(world, params.archipelago_world_extent)
	var source := world.tile_set.get_source(TileCatalog.SOURCE_ID) as TileSetAtlasSource
	var atlas := source.texture.get_image()
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.023
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	for variant in SUFFIXES.size():
		var crop := Image.create(CROP.x * TILE_SIZE, CROP.y * TILE_SIZE, false, Image.FORMAT_RGBA8)
		_render_crop(crop, world, source, atlas, noise, origin, variant)
		var file := "%s-%d-%s.png" % [output, seed_value, SUFFIXES[variant]]
		if crop.save_png(file) != OK:
			printerr("Could not save ", file)
			quit(1)
			return
		print("Saved ", file, " at tiles ", origin, " to ", origin + CROP)
	if not wide_path.is_empty():
		var comparison := "%s-%d-wide.png" % [output, seed_value]
		if _render_wide(wide_path, comparison, noise) != OK:
			printerr("Expected a 4096-tile, step-8 biome render and writable output: ", wide_path)
			quit(1)
			return
		print("Saved ", comparison)
	quit()


func _crop_origin(world, extent: int) -> Vector2i:
	var best := Vector2i.ZERO
	var best_count := -1
	for y in range(-extent + CROP.y, extent - CROP.y, 48):
		for x in range(-extent + CROP.x, extent - CROP.x, 48):
			var center := Vector2i(x, y)
			if world.biome_at(center) != BiomeCatalog.ARCHIPELAGO_DENSE:
				continue
			var origin := center - CROP / 2
			var count := 0
			for row in range(0, CROP.y, 3):
				for column in range(0, CROP.x, 3):
					if world.predict_cell(origin + Vector2i(column, row))[0] == TileCatalog.SWAMP:
						count += 1
			if count > best_count:
				best = origin
				best_count = count
	return best


func _render_crop(
	crop: Image,
	world,
	source: TileSetAtlasSource,
	atlas: Image,
	noise: FastNoiseLite,
	origin: Vector2i,
	variant: int
) -> void:
	for row in CROP.y:
		for column in CROP.x:
			var tile := Vector2i(column, row)
			var pixel := tile * TILE_SIZE
			var ground: Vector2i = world.predict_cell(origin + tile)[0]
			if not source.has_tile(ground):
				continue
			crop.blit_rect(atlas, source.get_tile_texture_region(ground), pixel)
			if variant == 0 or ground != TileCatalog.SWAMP:
				continue
			for dy in TILE_SIZE:
				for dx in TILE_SIZE:
					var offset := Vector2i(dx, dy)
					var sample := noise.get_noise_2dv(Vector2(pixel + offset))
					var detail := ((pixel.x + dx) * 13 + (pixel.y + dy) * 7) % 17
					crop.set_pixelv(pixel + offset, _swamp_color(sample, detail, variant))


func _swamp_color(sample: float, detail: int, variant: int) -> Color:
	if variant == 1:
		if sample > 0.17:
			return Color("#44758b") if detail < 15 else Color("#52879a")
		if sample > 0.10:
			return Color("#284e56")
		return Color("#547743") if detail < 14 else Color("#5d8147")
	if sample > 0.03:
		return Color("#8b774e") if detail < 14 else Color("#9c8456")
	if sample > -0.10:
		return Color("#655d3e")
	return Color("#5a7043") if detail < 14 else Color("#687c49")


func _render_wide(input: String, output: String, noise: FastNoiseLite) -> Error:
	# Preserve the source biome map and use its terrain panel as the common baseline.
	var source := Image.load_from_file(input)
	var stride := WIDE_PIXELS + WIDE_PAD
	if source == null or source.get_size() != Vector2i(1572, 772):
		return ERR_INVALID_DATA
	var comparison := Image.create(
		stride * 4 + WIDE_LEGEND_WIDTH, WIDE_PIXELS, false, Image.FORMAT_RGB8
	)
	var area := Rect2i(0, 0, WIDE_PIXELS, WIDE_PIXELS)
	var terrain := Rect2i(stride, 0, WIDE_PIXELS, WIDE_PIXELS)
	comparison.blit_rect(source, area, Vector2i.ZERO)
	var legend := Rect2i(stride * 3, 0, WIDE_LEGEND_WIDTH, WIDE_PIXELS)
	comparison.blit_rect(source, legend, Vector2i(stride * 4, 0))
	for variant in SUFFIXES.size():
		comparison.blit_rect(source, terrain, Vector2i(stride * (1 + variant), 0))
	for y in WIDE_PIXELS:
		for x in WIDE_PIXELS:
			if source.get_pixel(x, y).to_rgba32() != WIDE_DENSE:
				continue
			if source.get_pixel(stride + x, y).to_rgba32() != WIDE_SWAMP:
				continue
			var sample := noise.get_noise_2dv(Vector2(x, y) * 8 * TILE_SIZE)
			comparison.set_pixel(stride * 2 + x, y, _swamp_color(sample, 0, 1))
			comparison.set_pixel(stride * 3 + x, y, _swamp_color(sample, 0, 2))
	return comparison.save_png(output)
