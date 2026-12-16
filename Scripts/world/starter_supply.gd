extends RefCounted
## Plan sparse resource overrides after the starting castle has claimed its ground.

const WALK_STEPS := 12
const TREE_TARGET := 10
const STEPS := SpawnFinder.SPAWN_STEPS


static func populate(map, params: MapGenParams) -> void:
	if (
		not params.starter_wood
		or not params.starter_grove.is_empty()
		or not params.starter_rock.is_empty()
	):
		return
	var origin: Vector2i = map.resolve_player_spawn()
	var additions := {}
	if params.uses_default_starter_supply():
		additions = _plan(map, origin)
	else:
		for cell in SpawnFinder.starter_wood_cells(map, origin):
			additions[cell] = TileCatalog.TREE
	for cell: Vector2i in additions:
		if additions[cell] == TileCatalog.TREE:
			map.starter_grove[cell] = true
			params.starter_grove.append_array([cell.x, cell.y])
		else:
			map.starter_rock = cell
			params.starter_rock.assign([cell.x, cell.y])
		map.erase_cell(map.GROUND_DECOR_LAYER, cell)
		map.invalidate_painted_cell(cell)
	if not additions.is_empty():
		map.generate_chunk(map.map_to_local(origin))


static func _plan(map, origin: Vector2i) -> Dictionary:
	var added := {}
	var reserved := {origin: true}
	var placer := ConstructionPlacer.new(map)
	var targets: Array[Vector2i] = []
	for kind in [BuildCosts.MINE, BuildCosts.SAWMILL]:
		var site := _producer_site(map, origin, placer, kind, added, reserved, targets)
		if site.is_empty():
			continue
		if site.add_source:
			added[site.source] = TileCatalog.STONES if kind == BuildCosts.MINE else TileCatalog.TREE
		targets.append(site.anchor)
		reserved[site.anchor] = true
		reserved[site.source] = true
		for cell: Vector2i in site.footprint:
			reserved[cell] = true

	var nearby := _walk(map, origin, added)
	var count := _tree_count(map, nearby, added)
	# Work inward from the edge of the walk so the gate and nearby spawn spots stay open.
	var candidates: Array[Vector2i] = nearby.duplicate()
	candidates.reverse()
	for cell in candidates:
		if count >= TREE_TARGET:
			break
		if reserved.has(cell) or not _can_add(map, origin, cell):
			continue
		added[cell] = TileCatalog.TREE
		var after := _walk(map, origin, added)
		var next_count := _tree_count(map, after, added)
		if (
			next_count > count
			and targets.all(func(target: Vector2i) -> bool: return after.has(target))
			and _keeps_access(map, origin, added)
		):
			count = next_count
		else:
			added.erase(cell)
	return added


static func _producer_site(
	map,
	origin: Vector2i,
	placer: ConstructionPlacer,
	kind: StringName,
	added: Dictionary,
	reserved: Dictionary,
	targets: Array[Vector2i]
) -> Dictionary:
	var nearby := _walk(map, origin, added)
	var missing := (
		ConstructionPlacer.NOT_ADJACENT_TO_ROCK
		if kind == BuildCosts.MINE
		else ConstructionPlacer.NOT_ADJACENT_TO_TREE
	)
	var fallback := {}
	for anchor in nearby:
		if reserved.has(anchor):
			continue
		var foot := placer.footprint_of(kind, anchor)
		if (
			foot.any(func(cell: Vector2i) -> bool: return reserved.has(cell))
			or not foot.all(func(cell: Vector2i) -> bool: return nearby.has(cell))
		):
			continue
		var reasons := placer.can_place_geometry(kind, [anchor])
		if not reasons.is_empty() and reasons != [missing]:
			continue
		for step: Vector2i in STEPS:
			var source := anchor + step
			if foot.has(source) or reserved.has(source):
				continue
			var live: bool = (
				map.has_live_rock(source) if kind == BuildCosts.MINE else map.has_tree(source, true)
			)
			var site := {
				"anchor": anchor, "footprint": foot, "source": source, "add_source": not live
			}
			if live and reasons.is_empty():
				return site
			if not fallback.is_empty() or reasons != [missing] or not _can_add(map, origin, source):
				continue
			added[source] = TileCatalog.STONES if kind == BuildCosts.MINE else TileCatalog.TREE
			var after := _walk(map, origin, added)
			if (
				after.has(anchor)
				and targets.all(func(target: Vector2i) -> bool: return after.has(target))
				and _keeps_access(map, origin, added)
			):
				fallback = site
			added.erase(source)
	return fallback


static func _can_add(map, origin: Vector2i, cell: Vector2i) -> bool:
	var offset := cell - origin
	return (
		absi(offset.x) + absi(offset.y) > 2
		and map.predicted_clear(cell)
		and not map.has_bridge(cell)
	)


static func _keeps_access(map, origin: Vector2i, added: Dictionary) -> bool:
	return (
		(
			SpawnFinder
			. reachable_clear_cells(map, origin, SpawnFinder.SPAWN_MIN_REACHABLE, added)
			. size()
		)
		>= SpawnFinder.SPAWN_MIN_REACHABLE
	)


static func _walk(map, origin: Vector2i, added: Dictionary) -> Array[Vector2i]:
	if not map.is_clear_ground(origin):
		return []
	var queue: Array[Vector2i] = [origin]
	var seen := {origin: true}
	var head := 0
	for distance in range(WALK_STEPS):
		var end := queue.size()
		while head < end:
			var cell := queue[head]
			head += 1
			for step: Vector2i in STEPS:
				var next := cell + step
				if seen.has(next):
					continue
				seen[next] = true
				if not added.has(next) and map.is_clear_ground(next):
					queue.append(next)
	return queue


static func _tree_count(map, nearby: Array[Vector2i], added: Dictionary) -> int:
	var trees := {}
	for cell in nearby:
		for step: Vector2i in STEPS:
			var neighbor := cell + step
			if added.get(neighbor) == TileCatalog.TREE or map.has_tree(neighbor, true):
				trees[neighbor] = true
	return trees.size()
