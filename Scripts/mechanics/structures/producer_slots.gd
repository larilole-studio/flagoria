class_name ProducerSlots
extends RefCounted


static func status(map: TileMap, kind: StringName, owner: int) -> Vector2i:
	var count := 0
	var slots := 1
	var cities := map.get_node_or_null("../Cities") as Cities
	var placements: Dictionary = map.placed_structures()
	for id in placements:
		var entry: Dictionary = placements[id]
		if entry["owner"] != owner:
			continue
		var name: String = entry["name"]
		if name == kind:
			count += 1
		elif name == BuildCosts.CASTLE_FOUNDATION:
			slots += 1
		elif name == BuildCosts.CASTLE:
			if not entry.get("start_castle", false):
				slots += BuildingLevels.castle_tier(entry.get("upgrade_level", 0))
		elif cities != null and cities.cities.has(id):
			slots += 1
	return Vector2i(count, mini(slots, hard_cap()))


static func hard_cap() -> int:
	return mini(Tuning.PRODUCER_HARD_CAP, int(Tuning.value(&"building.producer_cap")))


static func cadence_factors(placements: Dictionary, kind: String) -> Dictionary:
	var primary := {}
	var rates := {}
	for id in placements:
		var entry: Dictionary = placements[id]
		if entry["name"] != kind:
			continue
		var owner: int = entry["owner"]
		var current := int(primary.get(owner, id))
		var level := int(entry.get("upgrade_level", 0))
		var current_level := int(placements[current].get("upgrade_level", 0))
		if (
			level > current_level
			or (level == current_level and entry["anchor"] < placements[current]["anchor"])
		):
			current = id
		primary[owner] = current
		rates[id] = 1.0
	for id in rates:
		var owner: int = placements[id]["owner"]
		var primary_id: int = primary[owner]
		if primary_id != id:
			rates[id] = extra_factor(kind, placements[primary_id].get("upgrade_level", 0))
	return rates


static func extra_factor(kind: String, primary_upgrade: int) -> float:
	var trade := TraderPost.offer()
	var build := BuildCosts.price(StringName(kind))
	var build_value := build.x * trade.y + build.y * trade.x
	if build_value <= 0:
		return 0.0
	var next := BuildingLevels.price(
		kind, mini(primary_upgrade + 1, BuildingLevels.MAX_PRODUCTION_LEVEL - 1)
	)
	var next_value := next.x * trade.y + next.y * trade.x
	return 1.0 / maxi(1, ceili(float(next_value) / build_value))
