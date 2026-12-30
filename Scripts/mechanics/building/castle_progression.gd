class_name CastleProgression
extends RefCounted
## Extra castle prerequisites shared by the preview and the authoritative purchase.

const WorldMap := preload("res://Scripts/world/TileMap.gd")

const TOWER_REQUIRED := "Needs a level 2+ defense tower within 12 cells of home"
const SOLDIERS_REQUIRED := "Needs 5 living soldiers"

const _HOME_TOWER_REACH := 12
const _CASTLE_SOLDIERS := 5
const _CARDINAL := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const GARRISON_SLOTS := 2
const GARRISON_REACH := 12


static func tier_choice_bit(upgrade: int) -> int:
	match upgrade:
		5:
			return 1
		10:
			return 2
	return 0


static func tier_perks(entry: Dictionary) -> Vector2i:
	var earned := BuildingLevels.castle_tier(entry.get("upgrade_level", 0)) - 1
	var choices := int(entry.get("garrison_tiers", 0)) & ((1 << earned) - 1)
	var garrison := (choices & 1) + ((choices >> 1) & 1)
	return Vector2i(earned - garrison, garrison)


static func barracks_bonus(map: TileMap, owner: int, anchor: Vector2i) -> int:
	if map == null:
		return 0
	var bonus := 0
	for entry: Dictionary in map.placed_structures().values():
		if entry["name"] != BuildCosts.CASTLE or entry["owner"] != owner or entry.get("hp", 0) <= 0:
			continue
		var offset: Vector2i = (entry["anchor"] - anchor).abs()
		if offset.x + offset.y <= GARRISON_REACH:
			bonus = maxi(bonus, tier_perks(entry).y * GARRISON_SLOTS)
	return bonus


static func barracks_capacity(map: TileMap, owner: int, anchor: Vector2i) -> int:
	return int(Tuning.value(&"soldiers.cap_per_barracks")) + barracks_bonus(map, owner, anchor)


static func refusals(map: WorldMap, owner: int) -> Array[String]:
	var reasons: Array[String] = []
	if not _has_home_tower(map, owner):
		reasons.append(TOWER_REQUIRED)
	if not _has_castle_garrison(map, owner):
		reasons.append(SOLDIERS_REQUIRED)
	return reasons


static func _has_home_tower(map: WorldMap, owner: int) -> bool:
	var home := StartCastle.home_anchor(map, owner)
	var towers := {}
	for entry: Dictionary in map.placed_structures().values():
		var anchor: Vector2i = entry["anchor"]
		var offset := (anchor - home).abs()
		if (
			entry["name"] == DefenseStats.WOOD
			and entry["owner"] == owner
			and int(entry.get("upgrade_level", 0)) >= 1
			and int(entry.get("hp", 0)) > 0
			and offset.x + offset.y <= _HOME_TOWER_REACH
		):
			towers[anchor] = true
	if towers.is_empty() or not WorldCellQueries.on_land(map, home):
		return false

	# Follow cardinal land cells, independent of walls, occupants and bridges.
	var frontier: Array[Vector2i] = [home]
	var seen := {home: true}
	for distance in range(_HOME_TOWER_REACH + 1):
		var next: Array[Vector2i] = []
		for cell in frontier:
			if towers.has(cell):
				return true
			if distance == _HOME_TOWER_REACH:
				continue
			for step in _CARDINAL:
				var neighbor: Vector2i = cell + step
				if not seen.has(neighbor):
					seen[neighbor] = true
					if WorldCellQueries.on_land(map, neighbor):
						next.append(neighbor)
		frontier = next
		if frontier.is_empty():
			break
	return false


static func _has_castle_garrison(map: WorldMap, owner: int) -> bool:
	var soldiers := map.get_parent().get_node_or_null("Soldiers") as SoldierRequests
	if soldiers == null:
		return false
	var living := 0
	for soldier: Soldier in soldiers.soldiers():
		if soldier.is_owned_alive(owner):
			living += soldier.living_members()
			if living >= _CASTLE_SOLDIERS:
				return true
	return false
