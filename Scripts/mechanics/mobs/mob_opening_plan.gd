class_name MobOpeningPlan
extends RefCounted
## Deterministic opening roster, starting with the largest islands.

const SCAN_RADIUS := 40  ## cells each side of the spawn cell
const MIN_ISLAND_CELLS := 40  ## smaller islands get no mobs
const CELLS_PER_MOB := 300  ## rate: one mob per this many island cells...
const MAX_PER_ISLAND := 3  ## rate: ...up to this many
const MAX_MOBS := 10  ## rate
const SAFE_RADIUS := 6  ## cells: no mob starts this close to the player spawn
const MIN_GAP := 4  ## cells between two mobs' start cells
const MIN_BEACH_CELLS := 12  ## sand cells an island needs for a crab


static func caps(rate: float) -> Dictionary:
	## Density and caps for a spawn rate: {cells_per_mob, per_island, total}.
	return {
		"cells_per_mob": maxi(1, roundi(CELLS_PER_MOB / rate)),
		"per_island": maxi(1, ceili(MAX_PER_ISLAND * rate)),
		"total": maxi(1, roundi(MAX_MOBS * rate)),
	}


static func plan(world: TileMap, origin: Vector2i, seed_value: int, rate := 1.0) -> Array:
	## [{type, cell}] for this map, largest island first. Same inputs,
	## same plan.
	var cap := caps(rate)
	var max_mobs: int = cap["total"]
	var clear := {}
	for x in range(-SCAN_RADIUS, SCAN_RADIUS + 1):
		for y in range(-SCAN_RADIUS, SCAN_RADIUS + 1):
			var c := origin + Vector2i(x, y)
			if world.predicted_clear(c):
				clear[c] = true
	var islands := _islands(clear)
	islands.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())

	var out: Array = []
	var taken: Array[Vector2i] = []
	for island in islands:
		if island.size() < MIN_ISLAND_CELLS or out.size() >= max_mobs:
			break
		var want := clampi(island.size() / int(cap["cells_per_mob"]), 1, cap["per_island"])
		var order: Array = island.filter(
			func(c: Vector2i) -> bool:
				return maxi(absi(c.x - origin.x), absi(c.y - origin.y)) > SAFE_RADIUS
		)
		order.sort_custom(
			func(a: Vector2i, b: Vector2i) -> bool:
				return MobSpawner.cell_rank(a, seed_value) < MobSpawner.cell_rank(b, seed_value)
		)
		var sand: Array = order.filter(
			func(c: Vector2i) -> bool:
				return MobSpawner.is_home_cell(world, c, MobCatalog.HOME_SAND)
		)
		var grass: Array = order.filter(
			func(c: Vector2i) -> bool:
				return MobSpawner.is_home_cell(world, c, MobCatalog.HOME_GRASS)
		)
		for slot in want:
			if out.size() >= max_mobs:
				break
			var type := MobCatalog.CRAB
			var pool := sand
			if slot > 0 or sand.size() < MIN_BEACH_CELLS:
				pool = grass
				type = MobSpawner.spawn_type(
					MobCatalog.HOME_GRASS, MobSpawner.cell_rank(island[0], seed_value) + slot
				)
			var cell = _first_free(pool, taken)
			if cell == null:
				continue
			taken.append(cell)
			out.append({"type": type, "cell": cell})
	return out


static func _islands(clear: Dictionary) -> Array:
	## 4-connected groups of `clear` cells, in scan order.
	var seen := {}
	var out: Array = []
	for start in clear.keys():
		if seen.has(start):
			continue
		seen[start] = true
		var group: Array[Vector2i] = [start]
		var head := 0
		while head < group.size():
			var cur: Vector2i = group[head]
			head += 1
			for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				var n: Vector2i = cur + d
				if clear.has(n) and not seen.has(n):
					seen[n] = true
					group.append(n)
		out.append(group)
	return out


static func _first_free(pool: Array, taken: Array[Vector2i]) -> Variant:
	for c in pool:
		var ok := true
		for t in taken:
			if maxi(absi(c.x - t.x), absi(c.y - t.y)) < MIN_GAP:
				ok = false
				break
		if ok:
			return c
	return null
