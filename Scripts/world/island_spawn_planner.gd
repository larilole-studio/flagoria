extends RefCounted

const MIN_DISTANCE := 44
const MAX_DISTANCE := 540
const FALLBACK_DISTANCE := 16
const SEARCH_RADIUS := 384
const SAMPLE_STEP := 9

var _map: TileMap
var _castle := StartCastle.structure()
var _origin: Vector2i
var _home: Variant
var _components := {}
var _groups := {}
var _coastal := {}
var _valid := {}


func _init(map: TileMap, map_seed: int) -> void:
	_map = map
	_origin = map.resolve_player_spawn()
	var bounds := Rect2i(
		_origin - Vector2i.ONE * SEARCH_RADIUS, Vector2i.ONE * (SEARCH_RADIUS * 2 + 1)
	)
	var extent: int = map.archipelago_world_extent
	if map.archipelago_spacing > 0 and extent > 0:
		bounds = bounds.intersection(
			Rect2i(-Vector2i.ONE * extent, Vector2i.ONE * (2 * extent + 1))
		)
	_home = StartCastle.find_anchor(map, _castle, _origin)
	var phase := posmod(map_seed, SAMPLE_STEP)
	var probes: Array[Vector2i] = []
	if _home is Vector2i:
		probes.append(_home)
	for y in range(bounds.position.y + phase, bounds.end.y, SAMPLE_STEP):
		for x in range(bounds.position.x + phase, bounds.end.x, SAMPLE_STEP):
			probes.append(Vector2i(x, y))

	for anchor in probes:
		if not bounds.has_point(anchor) or not _land(map, anchor):
			continue
		if not map.predicted_clear(anchor + StartCastle.GATE_FRONT):
			continue
		var component := _component(map, anchor, bounds, _components)
		if not _groups.has(component):
			_groups[component] = []
		_groups[component].append(anchor)
		_coastal[anchor] = SpawnFinder.SPAWN_STEPS.any(
			func(step: Vector2i) -> bool: return not _land(map, anchor + step * SAMPLE_STEP * 3)
		)


func plan(player_count: int) -> Array[Vector2i]:
	var selected: Array[Vector2i] = []
	if _home is Vector2i and _components.has(_home):
		selected.append(_home)
	var starts: Array[Vector2i] = selected.duplicate()
	if not selected.is_empty():
		_extend(selected, player_count, MIN_DISTANCE, MAX_DISTANCE, true)
		if selected.size() == player_count:
			return selected
	var best: Array[Vector2i] = selected.duplicate()
	for candidates: Array in _groups.values():
		for candidate: Vector2i in candidates:
			if _fits(candidate, true):
				if candidate not in starts:
					starts.append(candidate)
				break
	starts.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			if a == _home:
				return b != _home
			if b == _home:
				return false
			var da := a.distance_squared_to(_origin)
			var db := b.distance_squared_to(_origin)
			if da != db:
				return da < db
			return a.y < b.y if a.y != b.y else a.x < b.x
	)
	for start in starts:
		if start == _home:
			continue
		selected.assign([start])
		_extend(selected, player_count, MIN_DISTANCE, MAX_DISTANCE, true)
		if selected.size() == player_count:
			return selected
		if selected.size() > best.size():
			best = selected.duplicate()
	_extend(best, player_count, FALLBACK_DISTANCE, INF, true)
	_extend(best, player_count, FALLBACK_DISTANCE, INF, false)
	return best


func _extend(
	selected: Array[Vector2i], count: int, minimum: float, maximum: float, distinct: bool
) -> void:
	var used := {}
	for cell in selected:
		used[_components[cell]] = true
	var refused := {}
	while selected.size() < count:
		var next: Variant = null
		var score := -INF
		for component: int in _groups:
			if distinct and used.has(component):
				continue
			for cell: Vector2i in _groups[component]:
				if refused.has(cell) or (not distinct and not _coastal[cell]):
					continue
				var nearest := INF
				var farthest := 0.0
				for other in selected:
					var d := cell.distance_squared_to(other)
					nearest = minf(nearest, d)
					farthest = maxf(farthest, d)
				if nearest < minimum * minimum or farthest > maximum * maximum:
					continue
				var value := -farthest if maximum < INF else nearest
				if value > score:
					score = value
					next = cell
		if next == null:
			return
		if not _fits(next, maximum < INF):
			refused[next] = true
			continue
		selected.append(next)
		used[_components[next]] = true


func _fits(cell: Vector2i, require_reach: bool) -> bool:
	var front := cell + StartCastle.GATE_FRONT
	if not require_reach:
		return StartCastle.buildable(_map, _castle, front, true)
	if not _valid.has(cell):
		_valid[cell] = StartCastle.fits(_map, _castle, front, true)
	return _valid[cell]


static func _component(map: TileMap, start: Vector2i, bounds: Rect2i, seen: Dictionary) -> int:
	if seen.has(start):
		return seen[start]
	var id := seen.size() + 1
	var queue: Array[Vector2i] = [start]
	seen[start] = id
	var touches_edge := false
	var head := 0
	while head < queue.size():
		var tile := queue[head]
		head += 1
		for step: Vector2i in SpawnFinder.SPAWN_STEPS:
			var cell := tile + step
			if seen.has(cell):
				continue
			if not bounds.has_point(cell):
				touches_edge = touches_edge or _land(map, cell)
			elif _land(map, cell):
				seen[cell] = id
				queue.append(cell)
			else:
				seen[cell] = 0
	if touches_edge:
		id = -1
		for tile in queue:
			seen[tile] = id
	return id


static func _land(map: TileMap, cell: Vector2i) -> bool:
	return map.cell_altitude(cell, map.biome_at(cell)) > map.water_max_alt
