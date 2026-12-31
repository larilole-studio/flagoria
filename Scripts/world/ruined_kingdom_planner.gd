extends RefCounted
## Ordered, read-only site proposals for a fresh authoritative world.

const EARLY := "early"
const ABANDONED := "abandoned"
const VERSION := 1
const ANCHOR_LIMIT := 384
const OVERRIDE_ANCHOR_LIMIT := 2048
const GRID := 16
const APRON := 2
const SPAWN_BUFFER := 72
const SITE_SPACING := 64
const ALTITUDE_SPREAD := 0.18
const ACCESS_BUDGET := 768
const BRIDGE_SPAN := 64
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const DRY_GROUND := [
	TileCatalog.GRASS_A, TileCatalog.GRASS_B, TileCatalog.GRASS_C, TileCatalog.GRASS_D
]
const ABANDONED_HALVES := [Vector2i(8, 7), Vector2i(9, 7), Vector2i(9, 8)]


static func plan(
	map,
	params: MapGenParams,
	spawn: Vector2i,
	enabled := false,
	opening_cells: Array[Vector2i] = [],
	shells_only := false,
	upright := false
) -> Dictionary:
	## Pass the resolved map seeds and reserve any opening homes or alternate spawn cells.
	var sites: Array[Dictionary] = []
	var rejected := {}
	var result := {"sites": sites, "probed": 0, "rejected": rejected}
	if not enabled:
		return result

	var extent := params.archipelago_world_extent
	var target := 2
	if extent > 0 and extent <= 512:
		target = 1
	elif extent > 768:
		target = 3
	var width: int = [512, 768, 1024][target - 1]
	var window := Rect2i(spawn - Vector2i.ONE * width, Vector2i.ONE * (width * 2 + 1))
	if extent > 0 and (params.archipelago_spacing > 0 or params.boundary_falloff_tiles > 0):
		window = window.intersection(
			Rect2i(-Vector2i.ONE * extent, Vector2i.ONE * (extent * 2 + 1))
		)
	var protected := opening_cells.duplicate()
	protected.append(spawn)
	var seed_value := _seed(params)
	var preferred: Array[Vector2i] = []
	var fallback: Array[Vector2i] = []
	for anchor in _anchors(map, params, window, spawn, width, seed_value):
		var biome_id: int = map.biome_at(anchor)
		if _preferred_biome(biome_id):
			preferred.append(anchor)
		else:
			fallback.append(anchor)

	var castle := StructurePlacer.load_named("castle")
	var tower := null if shells_only else StructurePlacer.load_named("tower_wood")
	if castle == null or (tower == null and not shells_only):
		rejected["blueprint"] = 1
		return result
	var abandoned := target
	var early := target * 2
	if params.ruin_site_count > 0:
		abandoned = 0 if shells_only else int(params.ruin_site_count / 3.0)
		early = params.ruin_site_count - abandoned
	var remaining := {ABANDONED: 0 if shells_only else abandoned, EARLY: early}
	for pool in [preferred, fallback]:
		for anchor: Vector2i in pool:
			result["probed"] += 1
			var rng := RandomNumberGenerator.new()
			rng.seed = _mix(_mix(seed_value, anchor.x), anchor.y)
			var rotation := rng.randi_range(0, 3)
			var style := rng.randi()
			var half: Vector2i = ABANDONED_HALVES[rng.randi_range(0, ABANDONED_HALVES.size() - 1)]
			var reason := "terrain"
			var plots := {}
			for tier: String in [ABANDONED, EARLY]:
				if remaining[tier] == 0:
					continue
				for variant in 4:
					var turns := 0 if shells_only or upright else posmod(rotation + variant, 4)
					var center := anchor + _turn(Vector2i(3, -2) * (variant % 2), turns)
					var layout_half := _layout_half(tier, half, variant)
					var plot_half := _turn(layout_half, turns).abs()
					var plot := Rect2i(center - plot_half, plot_half * 2 + Vector2i.ONE)
					if not plots.has(plot):
						plots[plot] = _plot_rejection(
							map, plot, window, protected, sites, pool == fallback
						)
					reason = plots[plot]
					if not reason.is_empty():
						continue
					var site := _layout(center, plot, tier, layout_half, turns, style, variant)
					if shells_only:
						site["pieces"].resize(1)
						site["walls"].clear()
					var occupied := _layout_obstacles(map, site, castle, tower)
					if occupied.is_empty():
						reason = "footprint"
						continue
					if not _inside_access(map, site, occupied):
						reason = "courtyard"
						continue
					var toward_spawn := _distance(anchor, spawn) <= 192
					var access := _land_access(map, site, occupied, spawn, window, toward_spawn)
					if access.is_empty():
						reason = "access"
						continue
					site["access"] = access
					sites.append(site)
					remaining[tier] -= 1
					break
				if reason.is_empty():
					break
			if not reason.is_empty():
				rejected[reason] = int(rejected.get(reason, 0)) + 1
			if remaining[ABANDONED] == 0 and remaining[EARLY] == 0:
				return result
	return result


static func _anchors(
	map, params: MapGenParams, window: Rect2i, spawn: Vector2i, width: int, seed_value: int
) -> Array[Vector2i]:
	if not window.has_area():
		return []
	var first := Vector2i(
		floori(float(window.position.x) / GRID), floori(float(window.position.y) / GRID)
	)
	var last := Vector2i(
		floori(float(window.end.x - 1) / GRID), floori(float(window.end.y - 1) / GRID)
	)
	var home: Array[Vector2i] = []
	var near: Array[Vector2i] = []
	var far: Array[Vector2i] = []
	var near_islands: Array[Vector2i] = []
	var far_islands: Array[Vector2i] = []
	var island_centers := _island_centers(map, params.archipelago_spacing, window)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var mixed := _mix(_mix(seed_value, x), y)
			var jitter := Vector2i(mixed & 15, (mixed >> 9) & 15)
			var cell := Vector2i(x, y) * GRID + jitter
			if not window.has_point(cell) or _distance(cell, spawn) <= SPAWN_BUFFER:
				continue
			var distance := _distance(cell, spawn)
			var island := island_centers.has(Vector2i(x, y))
			if distance <= 192:
				home.append(cell)
			elif distance <= int(width / 2.0):
				(near_islands if island else near).append(cell)
			else:
				(far_islands if island else far).append(cell)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array[Vector2i] = []
	# Check the likely home component first.
	for i in mini(32, home.size()):
		out.append(_sample(home, rng))
	# Sample gentler island centers first and alternate distance bands.
	var limit := OVERRIDE_ANCHOR_LIMIT if params.ruin_site_count > 0 else ANCHOR_LIMIT
	_append_bands(out, near_islands, far_islands, rng, limit - 64)
	_append_bands(out, near, far, rng, limit)
	while out.size() < limit and not home.is_empty():
		out.append(_sample(home, rng))
	return out


static func _island_centers(map, spacing: int, window: Rect2i) -> Dictionary:
	var cells := {}
	if spacing < GRID * 2:
		return cells
	for y in range(
		floori(float(window.position.y) / spacing), ceili(float(window.end.y) / spacing)
	):
		for x in range(
			floori(float(window.position.x) / spacing), ceili(float(window.end.x) / spacing)
		):
			var square := Vector2i(x, y)
			if not map.archipelago_square_active(square):
				continue
			var center: Vector2 = map.archipelago_centre(square)
			var grid := Vector2i(floori(center.x / GRID), floori(center.y / GRID))
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					cells[grid + Vector2i(dx, dy)] = true
	return cells


static func _append_bands(
	out: Array[Vector2i],
	near: Array[Vector2i],
	far: Array[Vector2i],
	rng: RandomNumberGenerator,
	limit: int
) -> void:
	while out.size() < limit and (not near.is_empty() or not far.is_empty()):
		var band := near if (out.size() % 2 == 0 and not near.is_empty()) or far.is_empty() else far
		out.append(_sample(band, rng))


static func _sample(cells: Array[Vector2i], rng: RandomNumberGenerator) -> Vector2i:
	var index := rng.randi_range(0, cells.size() - 1)
	var cell := cells[index]
	cells[index] = cells.back()
	cells.pop_back()
	return cell


static func _seed(params: MapGenParams) -> int:
	var value := VERSION
	for part: int in [
		params.altitude_seed,
		params.moisture_seed,
		params.temperature_seed,
		params.items_seed,
		params.biome_seed
	]:
		value = _mix(value, part)
	return value


static func _mix(value: int, part: int) -> int:
	# Fixed-width integer mixing, with high bits folded in before multiplication.
	return (((value ^ part ^ (part >> 32)) & 0x7fffffff) * 16777619) & 0x7fffffff


static func _preferred_biome(biome_id: int) -> bool:
	return biome_id == BiomeCatalog.TEMPERATE or biome_id == BiomeCatalog.CONTINENTAL


static func _distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func _layout_half(tier: String, abandoned_half: Vector2i, variant: int) -> Vector2i:
	if tier == ABANDONED:
		return ABANDONED_HALVES[0] if variant == 3 else abandoned_half
	return Vector2i(6, 5) if variant < 2 else Vector2i(5, 4)


static func _layout(
	center: Vector2i,
	plot: Rect2i,
	tier: String,
	half: Vector2i,
	turns: int,
	style: int,
	variant: int
) -> Dictionary:
	var abandoned := tier == ABANDONED
	var keep_offset := Vector2i(style % 3 - 1, -1)
	if not abandoned:
		keep_offset = Vector2i((style + variant * 2) % 5 - 2, -(variant % 2))
	var gate := Vector2i(keep_offset.x, half.y)
	var castle_flag := center + _turn(keep_offset + Vector2i(0, 2), turns)
	var pieces: Array[Dictionary] = [{"name": "castle", "anchor": castle_flag, "rotation": turns}]
	var walls: Array[Vector2i] = []
	if abandoned:
		for side in [-1, 1]:
			var tower_center := Vector2i(side * (half.x - 2), half.y - 3)
			pieces.append(_tower(center, tower_center, turns))
		for y in range(-half.y, half.y + 1):
			for x in range(-half.x, half.x + 1):
				if absi(x) == half.x or absi(y) == half.y:
					walls.append(center + _turn(Vector2i(x, y), turns))
	elif variant < 2:
		if (style & 4) != 0:
			var side := 1 if (style & 8) != 0 else -1
			if keep_offset.x != 0:
				side = -signi(keep_offset.x)
			pieces.append(_tower(center, Vector2i(side * (half.x - 1), half.y - 2), turns))
		if (style & 16) != 0:
			for x in range(-half.x, half.x + 1):
				walls.append(center + _turn(Vector2i(x, -half.y), turns))
			if (style & 32) != 0:
				for y in range(-half.y + 1, -half.y + 4):
					walls.append(center + _turn(Vector2i(-half.x, y), turns))
	return {
		"tier": tier,
		"center": center,
		"plot": plot,
		"pieces": pieces,
		"walls": walls,
		"wall_family": WallSolver.STONE,
		"wall_hp": WallBuilder.STONE_HP,
		"gate": center + _turn(gate, turns) if abandoned else null,
		"approach": center + _turn(gate + Vector2i(0, APRON), turns),
		"castle_flag": castle_flag,
		"occupied": abandoned and (style & 256) != 0,
	}


static func _tower(center: Vector2i, local: Vector2i, rotation: int) -> Dictionary:
	return {
		"name": "tower_wood",
		"anchor": center + _turn(local + Vector2i.DOWN, rotation),
		"rotation": rotation
	}


static func _turn(cell: Vector2i, turns: int) -> Vector2i:
	for _index in turns:
		cell = Vector2i(-cell.y, cell.x)
	return cell


static func _plot_rejection(
	map, plot: Rect2i, window: Rect2i, protected: Array, sites: Array, fallback: bool
) -> String:
	var apron := plot.grow(APRON)
	if not window.encloses(apron):
		return "bounds"
	for cell: Vector2i in protected:
		if apron.intersects(
			Rect2i(cell - Vector2i.ONE * SPAWN_BUFFER, Vector2i.ONE * (SPAWN_BUFFER * 2 + 1))
		):
			return "spawn"
	for site: Dictionary in sites:
		if plot.grow(SITE_SPACING).intersects(site["plot"]):
			return "spacing"

	# Reject rough or wet plots on a small lattice before traversing the apron.
	var low := INF
	var high := -INF
	for y in range(apron.position.y, apron.end.y, 4):
		for x in range(apron.position.x, apron.end.x, 4):
			var cell := Vector2i(x, y)
			if _logical_ground(map, cell) not in DRY_GROUND:
				return "terrain"
			if plot.has_point(cell):
				var altitude: float = map.cell_altitude(cell, map.biome_at(cell))
				low = minf(low, altitude)
				high = maxf(high, altitude)
				if high - low > ALTITUDE_SPREAD:
					return "altitude"

	var biomes := [0, 0, 0, 0]
	for y in range(apron.position.y, apron.end.y):
		for x in range(apron.position.x, apron.end.x):
			var cell := Vector2i(x, y)
			if _logical_ground(map, cell) not in DRY_GROUND:
				return "terrain"
			if (
				map.has_bridge(cell)
				or map.has_wall(cell)
				or not map.structure_placement_at(cell).is_empty()
				or map.starter_grove.has(cell)
				or cell == map.starter_rock
			):
				return "occupied"
			if plot.has_point(cell):
				var biome_id: int = map.biome_at(cell)
				biomes[biome_id] += 1
				var altitude: float = map.cell_altitude(cell, biome_id)
				low = minf(low, altitude)
				high = maxf(high, altitude)
				if high - low > ALTITUDE_SPREAD:
					return "altitude"
	for biome_id in biomes.size():
		if biomes[biome_id] * 5 >= plot.get_area() * 4 and (fallback or _preferred_biome(biome_id)):
			return ""
	return "biome"


static func _layout_obstacles(
	map, site: Dictionary, castle: Structure, tower: Structure
) -> Dictionary:
	var occupied := {}
	var plot: Rect2i = site["plot"]
	for piece: Dictionary in site["pieces"]:
		var shape := Structure.rotated(
			castle if piece["name"] == "castle" else tower, piece["rotation"]
		)
		for cell: Vector2i in StructurePlacer.footprint(shape, piece["anchor"]):
			if not plot.has_point(cell) or occupied.has(cell) or not _piece_clear(map, cell):
				return {}
			occupied[cell] = true
	for cell: Vector2i in site["walls"]:
		if occupied.has(cell) or not _piece_clear(map, cell):
			return {}
		occupied[cell] = true
	return occupied


static func _piece_clear(map, cell: Vector2i) -> bool:
	var terrain: Array = map.predict_cell(cell)
	return terrain[1] == Vector2i(-1, -1) and map.ground_is_walkable(terrain[0])


static func _inside_access(map, site: Dictionary, occupied: Dictionary) -> bool:
	var plot: Rect2i = site["plot"]
	var pieces: Array = site["pieces"]
	var facing := _turn(Vector2i.DOWN, pieces[0]["rotation"])
	var across := _turn(Vector2i.RIGHT, pieces[0]["rotation"])
	var destination: Vector2i = site["castle_flag"] + facing
	var entrance: Vector2i = site["approach"]
	# Protect the approach in a straight line and two clear cells of each
	# courtyard row. The registered neutral perimeter gate can be traversed.
	var cell := entrance
	while cell != destination - facing:
		if not _walkable(map, cell, site["gate"], occupied):
			return false
		if plot.has_point(cell) and not site["walls"].has(cell):
			if not _walkable(map, cell + across, site["gate"], occupied):
				return false
		cell -= facing
	if pieces.size() == 1:
		return true

	var queue: Array[Vector2i] = [destination]
	var visited := {destination: true}
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		for step: Vector2i in STEPS:
			var next := at + step
			if (
				plot.has_point(next)
				and not visited.has(next)
				and _walkable(map, next, site["gate"], occupied)
			):
				visited[next] = true
				queue.append(next)
	for i in range(1, pieces.size()):
		var interaction: Vector2i = pieces[i]["anchor"] + facing
		if not visited.has(interaction):
			return false
	return true


static func _land_access(
	map, site: Dictionary, occupied: Dictionary, spawn: Vector2i, window: Rect2i, prefer_home: bool
) -> String:
	var approach: Vector2i = site["approach"]
	var todo: Array[Vector2i] = [approach]
	var seen := {approach: true}
	var shore := false
	var tried_bridges := 0
	var expanded := 0
	# Prefer a route toward the home. A clear bridge landing also qualifies.
	while not todo.is_empty() and expanded < ACCESS_BUDGET:
		var cell: Vector2i = todo.pop_back()
		expanded += 1
		if cell == spawn:
			return "home"
		var delta := spawn - cell
		var forward := Vector2i(signi(delta.x), 0)
		var other := Vector2i(0, signi(delta.y))
		if absi(delta.y) > absi(delta.x):
			forward = Vector2i(0, signi(delta.y))
			other = Vector2i(signi(delta.x), 0)
		if forward == Vector2i.ZERO:
			forward = Vector2i.RIGHT
		if other == Vector2i.ZERO:
			other = Vector2i.DOWN if forward.x != 0 else Vector2i.RIGHT
		for step: Vector2i in [-forward, -other, other, forward]:
			var next := cell + step
			if seen.has(next) or not window.has_point(next):
				continue
			seen[next] = true
			if _logical_ground(map, next) == TileCatalog.WATER:
				if not shore and tried_bridges < 16:
					tried_bridges += 1
					shore = _bridge_landing(map, next, step, window)
					if shore and not prefer_home:
						return "shore"
			elif (
				not map.has_bridge(next)
				and not map.has_wall(next)
				and map.structure_placement_at(next).is_empty()
				and _walkable(map, next, null, occupied)
			):
				todo.append(next)
	return "shore" if shore else ""


static func _bridge_landing(map, first: Vector2i, step: Vector2i, window: Rect2i) -> bool:
	for distance in range(0, BRIDGE_SPAN + 1):
		var cell := first + step * distance
		if not window.has_point(cell) or map.has_bridge(cell):
			return false
		if _logical_ground(map, cell) != TileCatalog.WATER:
			return (
				not map.has_wall(cell)
				and map.structure_placement_at(cell).is_empty()
				and _walkable(map, cell, null, {})
			)
	return false


static func _walkable(map, cell: Vector2i, gate: Variant, occupied: Dictionary) -> bool:
	if occupied.has(cell) and cell != gate:
		return false
	return map.predicted_clear(cell)


static func _logical_ground(map, cell: Vector2i) -> Vector2i:
	return map._sky.logical_ground(map, cell)
