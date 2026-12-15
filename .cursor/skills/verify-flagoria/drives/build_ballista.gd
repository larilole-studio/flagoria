## fixture
extends "res://.cursor/skills/verify-flagoria/drives/tower_upgrade.gd"
## launch: --seed 11


func after_upgrade(map: TileMap, _mobs: MobSpawner, anchor: Vector2i, _ground: Vector2i) -> bool:
	return await after_place(map, anchor)


func after_place(_map: TileMap, _anchor: Vector2i) -> bool:
	return true
