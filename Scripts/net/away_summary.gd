class_name AwaySummary
extends RefCounted


static func track(world: Node, offline: Dictionary) -> void:
	var recorded: Signal = world.get_node("BuildingHealth").building_damage_recorded
	recorded.connect(_record_offline_damage.bind(offline))
	var producers := world.get_node("ProductionUpgrades") as ProductionUpgrades
	producers.dormant_production.connect(_credit_production.bind(offline))


static func holdings_of(world: Node, owner: int) -> Dictionary:
	var map: TileMap = world.get_node("worldMap")
	var cities: Cities = world.get_node("Cities")
	var holdings := {}
	var placements: Dictionary = map.placed_structures()
	for id: int in placements:
		var entry: Dictionary = placements[id]
		if entry["owner"] != owner:
			continue
		var kind: String = entry["name"]
		var key := WorldSave.cell_key(entry["anchor"])
		if kind == BuildCosts.CASTLE:
			holdings["castle/" + key] = "castle"
		elif kind == BuildCosts.CASTLE_FOUNDATION:
			holdings["foundation/" + key] = "foundation"
		elif DefenseStats.TYPES.has(kind):
			holdings["tower/" + key] = "outpost"
		if cities.cities.has(id):
			holdings["city/" + key] = "city"
	return holdings


static func record_damage(record: Dictionary, entry: Dictionary, amount: int) -> void:
	var marker: Variant = record.get("away")
	if not marker is Dictionary:
		return
	var damage: Variant = marker.get("damage")
	if not damage is Dictionary:
		damage = {}
		marker["damage"] = damage
	var name: String = entry["name"]
	var key := name + "/" + WorldSave.cell_key(entry["anchor"])
	var row: Variant = damage.get(key)
	var prior := int(row[1]) if row is Array and row.size() == 2 else 0
	damage[key] = [name, prior + amount]


static func _record_offline_damage(entry: Dictionary, amount: int, offline: Dictionary) -> void:
	record_damage(_record_for_owner(offline, entry["owner"]), entry, amount)


static func _credit_production(owner: int, amount: Vector2i, offline: Dictionary) -> void:
	var record := _record_for_owner(offline, owner)
	if record.is_empty():
		return
	var balance := PlayerSave.balance_of(record)
	record["wood"] = mini(balance.x + amount.x, 2147483647)
	record["stone"] = mini(balance.y + amount.y, 2147483647)


static func _record_for_owner(offline: Dictionary, owner: int) -> Dictionary:
	for record: Variant in offline.values():
		if record is Dictionary and record.get("owner") == owner:
			return record
	return {}


static func report_of(record: Dictionary, holdings: Dictionary, collected: Vector2i) -> Dictionary:
	var marker: Variant = record.get("away")
	if not marker is Dictionary:
		return {}
	var before: Variant = marker.get("holdings", {})
	var damage: Variant = marker.get("damage", {})
	var hits := []
	if damage is Dictionary:
		for row: Variant in damage.values():
			if row is Array and row.size() == 2 and (row[1] is int or row[1] is float):
				hits.append([str(row[0]), int(row[1])])
	return {
		"collected": collected,
		"damage": hits,
		"lost": _difference(before, holdings) if before is Dictionary else {},
		"gained": _difference(holdings, before) if before is Dictionary else {},
	}


static func _difference(from: Dictionary, to: Dictionary) -> Dictionary:
	var tally := {}
	for key in from:
		if not to.has(key):
			var label: String = str(from[key])
			tally[label] = tally.get(label, 0) + 1
	return tally
