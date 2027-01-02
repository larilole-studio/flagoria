class_name StructureSaves
extends RefCounted
## Placed structures and free-form walls in world saves (world.structures,
## #42; docs/world-saves.md). A placement is an entry on its anchor cell
## ({"structure", "owner", "order"}), a free-form wall an entry on its cell
## ({"wall": "palisade"}). Tower ownership is the placement's owner, so flag
## colours and cities (rebuilt from the towers and walls) come back with them.
## Host alone: a joining peer gets the restored list with the map (#278).

const _WorldMap := preload("res://Scripts/world/TileMap.gd")

const PALISADE := "palisade"
const STONE_WALL := "stone"


static func sync_rows(placements: Dictionary, include_identity: bool, selected := []) -> Array:
	var out := []
	var ids: Array = selected
	if ids.is_empty():
		ids = placements.keys()
		ids.sort()
	for id in ids:
		if not placements.has(id):
			continue
		var placement: Dictionary = placements[id]
		var turns := int(placement.get("rotation", 0))
		var row := [placement["name"], placement["owner"], placement["anchor"]]
		if include_identity:
			row.append_array([turns, id, placement.get("start_castle", false)])
			if placement.has("home_owner"):
				row.append_array(
					[placement.get("hp"), placement.get("upgrade_level"), placement["home_owner"]]
				)
			else:
				if placement.has("hp"):
					row.append(placement["hp"])
				if placement.has("upgrade_level"):
					row.append(placement["upgrade_level"])
			var garrison_tiers := int(placement.get("garrison_tiers", 0))
			if garrison_tiers > 0:
				if row.size() == 8:
					row.append(0)
				row.append(garrison_tiers)
		elif turns != 0:
			row.append(turns)
		out.append(row)
	return out


static func apply_sync_rows(
	placer: StructurePlacer, list: Array, wall_rows: Variant = null, append := false
) -> int:
	## Restore authoritative join or save rows before chunks draw.
	if not append:
		placer.clear()
	var changed: Array[Rect2i] = []
	var blueprints := {}
	for entry in list:
		if (
			not entry is Array
			or entry.size() < 3
			or not entry[0] is String
			or not entry[1] is int
			or not entry[2] is Vector2i
		):
			continue
		entry = normalize_tower_row(entry)
		var turns: int = entry[3] if entry.size() >= 4 and entry[3] is int else 0
		var id := int(entry[4]) if entry.size() >= 5 else 0
		if append and id > 0 and placer._placed.has(id):
			continue
		var name: String = entry[0]
		if not blueprints.has(name):
			blueprints[name] = StructurePlacer.load_named(name)
		var structure: Structure = blueprints[name]
		if structure != null:
			var placed_id := placer._write(structure, entry[2], entry[1], turns, id, false)
			var placed := Structure.rotated(structure, turns)
			changed.append(Rect2i(entry[2] - placed.anchor, placed.size))
			var garrison_tiers := int(entry[9]) if entry.size() >= 10 and entry[9] is int else 0
			if entry.size() >= 6 and entry[5] == true:
				placer.mark_start_castle(placed_id, int(entry[8]) if entry.size() >= 9 else 0)
			if entry.size() >= 7 and (entry[6] is int or entry[6] is float):
				var hp := int(entry[6])
				if (
					hp > 0
					or (hp == 0 and placer.placement_details(placed_id).get("start_castle", false))
				):
					if (
						entry.size() < 8
						or entry[7] == null
						or not placer.set_upgrade_level(
							placed_id, int(entry[7]), hp, garrison_tiers
						)
					):
						placer.set_building_hp(placed_id, hp)
	if wall_rows != null:
		placer._map._walls.replace_from_host(wall_rows, true)
	elif not append:
		placer._map._walls.resolve()
	if not changed.is_empty() and not placer._map.get_used_rect().has_area():
		placer._map.ground_changed.emit(changed[0])
	else:
		for bounds in changed:
			placer._map.ground_changed.emit(bounds)
	return placer._placed.size()


static func to_changes(map: _WorldMap) -> Dictionary[String, Dictionary]:
	## The map's placements and free-form walls as world.structures entries.
	var out: Dictionary[String, Dictionary] = {}
	var order := 0
	var placements := map.placed_structures()
	var ids := placements.keys()
	ids.sort()
	for id: int in ids:
		var placement: Dictionary = placements[id]
		var name: String = placement["name"]
		var cell_data := {"structure": name, "owner": placement["owner"], "order": order}
		if int(placement.get("rotation", 0)) != 0:
			cell_data["rotation"] = int(placement["rotation"])
		for field in ["hp", "upgrade_level", "garrison_tiers"]:
			if placement.has(field):
				cell_data[field] = placement[field]
		if name == BuildCosts.NAMED_STRUCTURES[BuildCosts.CASTLE]:
			cell_data["start_castle"] = placement.get("start_castle", false)
			if placement.has("home_owner"):
				cell_data["home_owner"] = placement["home_owner"]
		if name == MineProduction.STRUCTURE_NAME:
			cell_data["production_elapsed"] = map.mine_production.elapsed(id)
		elif name == SawmillProduction.STRUCTURE_NAME:
			cell_data["production_elapsed"] = map.sawmill_production.elapsed(id)
		_put(out, placement["anchor"], cell_data)
		order += 1
	for row: Array in map.free_wall_cells(true):
		var level: int = row[4]
		var material := STONE_WALL if level >= WallProgression.STONE_LEVEL else PALISADE
		var entry := {"wall": material}
		if level > 1:
			entry["level"] = level
		if row[1] > 0:
			entry["owner"] = row[1]
		if row[2]:
			entry["gate"] = true
		if row[3] < WallProgression.max_hp(level):
			entry["hp"] = row[3]
		_put(out, row[0], entry)
	return out


static func _on_land(map: _WorldMap, structure: Structure, anchor: Vector2i, turns: int) -> bool:
	return StructurePlacer.footprint(Structure.rotated(structure, turns), anchor).keys().all(
		func(cell: Vector2i) -> bool: return WorldCellQueries.on_land(map, cell)
	)


static func normalize_tower_row(entry: Array) -> Array:
	if entry[0] != DefenseStats.LEGACY_BALLISTA:
		return entry
	var current := entry.duplicate()
	if current.size() < 8:
		current.resize(8)
	if entry.size() < 5:
		current[4] = 0
	var old_level: Variant = current[7]
	var bonus := 20 * clampi(int(old_level), 0, 2) if old_level is int or old_level is float else 0
	if not (current[6] is int or current[6] is float) or int(current[6]) <= 0:
		current[6] = DefenseStats.LEGACY_BALLISTA_HP + bonus
	current[0] = DefenseStats.WOOD
	current[7] = DefenseStats.BALLISTA_LEVEL
	return current


static func restore(changes: Dictionary, map: _WorldMap) -> int:
	## Put back the placements, then the free-form walls (so they join the
	## structure walls), from to_changes entries. Call it after the params are
	## applied, before any chunk is drawn. Drop unknown structures, placements
	## and walls on void, and bad keys. Return the count of restored placements and walls.
	var cities := map.get_parent().get_node_or_null("Cities") as Cities
	if cities != null and not changes.is_empty():
		cities.on_world_cleared()
	var placed := []
	var walls: Array = []
	for chunk in changes:
		for key in changes[chunk]:
			var entry = changes[chunk][key]
			var cell = WorldSave.parse_cell(str(key))
			if cell == null or not entry is Dictionary:
				continue
			var name := str(entry.get("structure", ""))
			var blueprint := DefenseStats.WOOD if name == DefenseStats.LEGACY_BALLISTA else name
			var structure := StructurePlacer.load_named(blueprint)
			var rotation: Variant = entry.get("rotation", 0)
			var turns := int(rotation) if rotation is int or rotation is float else 0
			var raw_upgrade: Variant = entry.get("upgrade_level")
			var upgrade := int(raw_upgrade) if raw_upgrade is int or raw_upgrade is float else 0
			var raw_garrison: Variant = entry.get("garrison_tiers")
			var garrison := int(raw_garrison) if raw_garrison is int or raw_garrison is float else 0
			if structure != null and _on_land(map, structure, cell, turns):
				placed.append(
					[
						int(entry.get("order", 0)),
						entry["structure"],
						int(entry.get("owner", 0)),
						cell,
						turns,
						entry.get("start_castle"),
						entry.get("production_elapsed"),
						entry.get("hp"),
						upgrade,
						int(entry.get("home_owner", 0)),
						garrison
					]
				)
			elif (
				entry.get("wall") in [PALISADE, STONE_WALL] and WorldCellQueries.on_land(map, cell)
			):
				var legacy_level := (
					WallProgression.STONE_LEVEL if entry["wall"] == STONE_WALL else 1
				)
				var raw_level: Variant = entry.get("level", legacy_level)
				var level := legacy_level
				if raw_level is int or raw_level is float:
					level = clampi(int(raw_level), 1, WallProgression.MAX_LEVEL)
				var maximum := WallProgression.max_hp(level)
				walls.append(
					[
						cell,
						int(entry.get("owner", 0)),
						entry.get("gate") == true,
						int(entry.get("hp", maximum)),
						level
					]
				)
	placed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var list := []
	var castle_owners := {}
	for p: Array in placed:
		var starting := false
		if p[1] == BuildCosts.NAMED_STRUCTURES[BuildCosts.CASTLE]:
			# Older saves recorded the starting castle as the owner's first castle.
			starting = bool(p[5]) if p[5] != null else not castle_owners.has(p[2])
			castle_owners[p[2]] = true
		list.append([p[1], p[2], p[3], p[4], 0, starting, p[7], p[8], p[9], p[10]])
	var count: int = map.replace_structures(list) if not list.is_empty() else 0
	for p: Array in placed:
		if p[1] == MineProduction.STRUCTURE_NAME:
			var mine := map.structure_placement_at(p[3])
			map.mine_production.restore_elapsed(mine["id"], p[6])
		elif p[1] == SawmillProduction.STRUCTURE_NAME:
			var sawmill := map.structure_placement_at(p[3])
			if sawmill.get("name") == p[1] and sawmill.get("anchor") == p[3]:
				map.sawmill_production.restore_elapsed(sawmill["id"], p[6])
	if (
		not walls.is_empty()
		and walls.all(func(row: Array) -> bool: return not map.has_wall(row[0]))
	):
		map.replace_wall_cells_from_host(map.free_wall_cells(true) + walls)
		count += walls.size()
	if count > 0 and cities != null:
		cities.refresh_after_structure_restore()
	return count


static func adopt_start_castle(map: _WorldMap, owner: int) -> bool:
	## When a restored save already holds peer `owner`'s castle, make its gate
	## front the spawn (as place_start_castle does) and return true, so no
	## second castle is placed on a loaded world.
	var placements := map.placed_structures()
	var ids := placements.keys()
	ids.sort()
	for id in ids:
		var p: Dictionary = placements[id]
		if StartCastle.belongs_to(p, owner):
			map.set_castle_spawn(p["anchor"] + StartCastle.GATE_FRONT)
			return true
	return false


static func _put(out: Dictionary, cell: Vector2i, entry: Dictionary) -> void:
	var chunk := WorldSave.chunk_key(cell)
	if not out.has(chunk):
		out[chunk] = {}
	out[chunk][WorldSave.cell_key(cell)] = entry
