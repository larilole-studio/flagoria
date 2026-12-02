class_name MineProduction
extends "res://Scripts/mechanics/structures/placement_production.gd"
## Configures the shared production clock for a mine placement.

const STRUCTURE_NAME := BuildCosts.NAMED_STRUCTURES[BuildCosts.MINE]


func _init(map: TileMap) -> void:
	super(
		map, &"mine.cycle_seconds", &"mine.stone_per_cycle", Inventory.STONE, &"receive_mine_stone"
	)


func register_mine(id: int) -> void:
	_register_placement(id)


func remove_mine(id: int) -> void:
	_remove_placement(id)
