extends RefCounted
## Pending first claims. Placement ids identify live buildings and wall deletions prune cells.

const META := &"ruined_sites"

var _map: Node
var _sites := {}
var _by_piece := {}
var _by_wall := {}


static func for_map(map):
	if not map.has_meta(META):
		var registry = (load("res://Scripts/world/ruined_sites.gd") as GDScript).new()
		registry._map = map
		map.set_meta(META, registry)
	return map.get_meta(META)


func clear() -> void:
	_sites.clear()
	_by_piece.clear()
	_by_wall.clear()


func register(
	tier: String, anchor: Vector2i, towers: Array, walls: Array, gate: Variant, occupied := false
) -> bool:
	var id := WorldSave.cell_key(anchor)
	var castle := _neutral_castle(anchor, tier)
	if (
		castle == 0
		or _by_piece.has(castle)
		or tier not in ["early", "abandoned"]
		or (occupied and tier != "abandoned")
	):
		return false
	if towers.size() > (2 if tier == "abandoned" else 1) or walls.size() > 68:
		return false
	if gate != null and (tier != "abandoned" or not walls.has(gate) or not _wall(gate).get("gate")):
		return false
	var tower_ids := {}
	for tower: Vector2i in towers:
		var member := _neutral_building(tower, "tower_wood")
		if member == 0 or _by_piece.has(member) or tower_ids.has(member):
			return false
		tower_ids[member] = tower
	var wall_cells := {}
	for cell: Vector2i in walls:
		var wall := _wall(cell)
		if (
			wall.get("owner") != 0
			or wall.get("family") != WallSolver.STONE
			or _by_wall.has(cell)
			or wall_cells.has(cell)
			or wall.get("gate", false) != (cell == gate)
		):
			return false
		wall_cells[cell] = true
	_sites[id] = {
		"tier": tier,
		"anchor": anchor,
		"castle": castle,
		"towers": tower_ids,
		"walls": wall_cells,
		"gate": gate,
		"occupied": occupied,
	}
	_by_piece[castle] = id
	for member: int in tower_ids:
		_by_piece[member] = id
	for cell: Vector2i in wall_cells:
		_by_wall[cell] = id
	return true


func snapshot() -> Array:
	var rows := []
	for id: String in _sites:
		var site: Dictionary = _sites[id]
		var row := [
			id,
			site.tier,
			WorldSave.cell_key(site.anchor),
			site.towers.values().map(WorldSave.cell_key),
			site.walls.keys().map(WorldSave.cell_key),
			"" if site.gate == null else WorldSave.cell_key(site.gate),
		]
		if site.occupied:
			row.append(true)
		rows.append(row)
	return rows


func restore(rows: Array) -> void:
	clear()
	for row in rows.slice(0, MapGenParams.MAX_RUIN_SITES):
		if not row is Array or row.size() not in [6, 7] or not row[1] is String:
			continue
		var castle: Variant = WorldSave.parse_cell(str(row[2]))
		if castle == null or row[0] != WorldSave.cell_key(castle):
			continue
		var towers: Variant = _parse_cells(row[3], 2)
		var walls: Variant = _parse_cells(row[4], 68)
		var gate: Variant = WorldSave.parse_cell(str(row[5]))
		if towers == null or walls == null or (row[5] != "" and gate == null):
			continue
		register(row[1], castle, towers, walls, gate, row.size() == 7 and row[6] == true)


func is_pending_castle(id: int) -> bool:
	return _by_piece.has(id) and _sites[_by_piece[id]].castle == id


func is_pending_satellite(id: int) -> bool:
	return _by_piece.has(id) and _sites[_by_piece[id]].castle != id


func is_occupied(id: int) -> bool:
	return is_pending_castle(id) and _sites[_by_piece[id]].occupied


func occupied_anchors() -> Dictionary[Vector2i, bool]:
	var anchors: Dictionary[Vector2i, bool] = {}
	for site: Dictionary in _sites.values():
		if site.occupied:
			anchors[site.anchor] = true
	return anchors


func living_defenders(id: int) -> int:
	if not is_occupied(id):
		return 0
	var soldiers := _map.get_node_or_null("../Soldiers") as SoldierRequests
	if soldiers == null:
		return 0
	var count := 0
	for soldier: Soldier in soldiers.soldiers():
		if (
			soldier.ruin_site == _by_piece[id]
			and soldier.is_owned_alive(StructurePlacer.OWNER_MOBS)
		):
			count += 1
	return count


func allows_neutral_gate(cell: Vector2i) -> bool:
	return _by_wall.has(cell) and _sites[_by_wall[cell]].gate == cell


func forget_placement(id: int) -> void:
	if not _by_piece.has(id):
		return
	var key: String = _by_piece[id]
	var site: Dictionary = _sites[key]
	if site.castle == id:
		_drop(key)
	else:
		site.towers.erase(id)
		_by_piece.erase(id)


func forget_wall(cell: Vector2i) -> void:
	if not _by_wall.has(cell):
		return
	var site: Dictionary = _sites[_by_wall[cell]]
	site.walls.erase(cell)
	if site.gate == cell:
		site.gate = null
	_by_wall.erase(cell)


func claim(id: int, owner: int) -> Dictionary:
	if owner <= 0 or not is_pending_castle(id) or not _map.multiplayer.is_server():
		return {}
	if living_defenders(id) > 0:
		return {}
	var batch := _claim_batch(_by_piece[id], owner)
	if batch.is_empty():
		return {}
	var anchor: Vector2i = _sites[batch.site_id].anchor
	_transfer(batch)
	var campaign := _map.get_node_or_null("../RuinCampaign")
	if campaign != null:
		campaign.record_ruin(anchor)
	return batch


func apply_claim(batch: Dictionary) -> bool:
	var id: Variant = batch.get("site_id")
	var owner: Variant = batch.get("owner")
	if not id is String or not owner is int or owner <= 0 or not _sites.has(id):
		return false
	if batch != _claim_batch(id, owner):
		return false
	_transfer(batch)
	return true


func _claim_batch(id: String, owner: int) -> Dictionary:
	var site: Dictionary = _sites[id]
	if _neutral_castle(site.anchor, site.tier) != site.castle:
		return {}
	var placements := [site.castle]
	for member: int in site.towers:
		if _neutral_building(site.towers[member], "tower_wood") == member:
			placements.append(member)
	var walls: Array[Vector2i] = []
	for cell: Vector2i in site.walls:
		var wall := _wall(cell)
		if wall.get("owner") == 0 and wall.get("family") == WallSolver.STONE:
			walls.append(cell)
	return {"site_id": id, "owner": owner, "placements": placements, "walls": walls}


func _transfer(batch: Dictionary) -> void:
	_drop(batch.site_id)
	for id: int in batch.placements:
		_map._structures.set_owner(id, batch.owner, false)
	_map._walls.set_neutral_owners(batch.walls, batch.owner)
	_map._structures.health_display_changed.emit()


func _drop(id: String) -> void:
	var site: Dictionary = _sites[id]
	_by_piece.erase(site.castle)
	for member: int in site.towers:
		_by_piece.erase(member)
	for cell: Vector2i in site.walls:
		_by_wall.erase(cell)
	_sites.erase(id)


func _neutral_castle(anchor: Vector2i, tier: String) -> int:
	var id := _neutral_building(anchor, BuildCosts.CASTLE)
	if id == 0 and tier == "early":
		return _neutral_building(anchor, BuildCosts.CASTLE_FOUNDATION)
	return id


func _neutral_building(anchor: Vector2i, blueprint: StringName) -> int:
	var row: Dictionary = _map.structure_placement_at(anchor)
	if (
		row.get("anchor") != anchor
		or row.get("name") != blueprint
		or row.get("owner") != 0
		or row.get("start_castle", false)
		or row.get("home_owner", 0) > 0
	):
		return 0
	return row.id


func _wall(cell: Vector2i) -> Dictionary:
	return _map.wall_state(cell)


static func _parse_cells(keys: Variant, max_cells: int) -> Variant:
	if not keys is Array or keys.size() > max_cells:
		return null
	var cells: Array[Vector2i] = []
	for key in keys:
		var cell: Variant = WorldSave.parse_cell(str(key))
		if cell == null:
			return null
		cells.append(cell)
	return cells
