extends RefCounted
## Stage prerequisites for drives that exercise castle placement through input.


static func stage_tower(
	map: TileMap, upgrades: DefenseUpgrades, avoid: Array[Vector2i] = []
) -> bool:
	var home := StartCastle.home_anchor(map, 1)
	var tower := StructurePlacer.load_named(DefenseStats.WOOD)
	for direction in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
		for distance in range(1, 13):
			var anchor: Vector2i = home + direction * distance
			if not WorldCellQueries.on_land(map, anchor):
				break
			if StructurePlacer.footprint(tower, anchor).keys().any(avoid.has):
				continue
			if not map.can_place_structure(tower, anchor).is_empty():
				continue
			var id: int = map.place_structure(tower, anchor, 1)
			return id > 0 and upgrades.upgrade(id, 1)
	return false


static func stage_squad(map: TileMap, soldiers: SoldierRequests) -> bool:
	var home := StartCastle.home_anchor(map, 1)
	return (
		(
			soldiers
			. spawn_saved(
				{
					"pos": map.map_to_local(map.resolve_player_spawn()),
					"owner": 1,
					"order": "hold",
					"members": [home, home, home, home, home],
					"hp": 20,
				}
			)
		)
		!= null
	)
